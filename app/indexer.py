"""RAG indexer - Container Apps Job INSIDE the network (enterprise: Search is private, CI runner can't reach it).

Docs baked into image (/app/docs). Chunk = "## " section. Embeddings THROUGH gateway (team pays), upload with managed identity.
Idempotent: index schema PUT, documents mergeOrUpload.
"""

import os
import pathlib
import sys

import httpx
from azure.identity import DefaultAzureCredential

GATEWAY = os.environ["GATEWAY_URL"].rstrip("/")
TEAM_KEY = os.environ["TEAM_KEY"]
SEARCH = os.environ["SEARCH_ENDPOINT"].rstrip("/")
INDEX = os.getenv("SEARCH_INDEX", "insurance-docs")
EMBED = os.getenv("EMBED_DEPLOYMENT", "text-embedding-3-small")
DOCS = pathlib.Path(os.getenv("DOCS_DIR", "/app/docs"))
DIMENSIONS = 1536
SEARCH_API = "2024-07-01"

SCHEMA = {
    "name": INDEX,
    "fields": [
        {"name": "id", "type": "Edm.String", "key": True, "filterable": True},
        {"name": "title", "type": "Edm.String", "searchable": True, "filterable": True},
        {"name": "section", "type": "Edm.String", "searchable": True},
        {"name": "content", "type": "Edm.String", "searchable": True, "analyzer": "en.microsoft"},
        {
            "name": "contentVector",
            "type": "Collection(Edm.Single)",
            "searchable": True,
            "retrievable": False,
            "stored": False,  # Free tier 50 MB - vectors only in index
            "dimensions": DIMENSIONS,
            "vectorSearchProfile": "default",
        },
    ],
    "vectorSearch": {"algorithms": [{"name": "hnsw", "kind": "hnsw"}], "profiles": [{"name": "default", "algorithm": "hnsw"}]},
}


def chunks() -> list[dict]:
    out = []
    for path in sorted(DOCS.glob("*.md")):
        if path.name == "README.md":
            continue
        text = path.read_text()
        title = text.splitlines()[0].removeprefix("# ")
        for i, part in enumerate(text.split("\n## ")[1:], 1):
            section, _, body = part.partition("\n")
            out.append({"id": f"{path.stem}-{i}", "title": title, "section": section, "content": body.strip()})
    return out


def main() -> None:
    token = DefaultAzureCredential().get_token("https://search.azure.com/.default").token
    search = httpx.Client(base_url=SEARCH, headers={"Authorization": f"Bearer {token}"}, params={"api-version": SEARCH_API}, timeout=60)

    search.put(f"/indexes/{INDEX}", json=SCHEMA).raise_for_status()

    docs = chunks()
    r = httpx.post(
        f"{GATEWAY}/openai/deployments/{EMBED}/embeddings",
        params={"api-version": "2024-10-21"},
        headers={"api-key": TEAM_KEY},
        json={"input": [d["content"] for d in docs]},
        timeout=60,
    )
    r.raise_for_status()
    for doc, item in zip(docs, r.json()["data"], strict=True):
        doc |= {"@search.action": "mergeOrUpload", "contentVector": item["embedding"]}

    result = search.post(f"/indexes/{INDEX}/docs/index", json={"value": docs})
    result.raise_for_status()
    failed = [d["key"] for d in result.json()["value"] if not d["status"]]
    print(f"{len(docs) - len(failed)}/{len(docs)} chunks indexed, {r.json()['usage']['total_tokens']} embedding tokens")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
