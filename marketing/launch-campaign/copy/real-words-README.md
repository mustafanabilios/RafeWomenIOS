# Real reviews and comments

`real-reviews.json` and `real-comments.json` start empty on purpose. Only real words from real people go in, copied exactly, with permission. `python3 source/wave2.py reviews` renders an entry only when every field is filled and `"permission"` is `true`.

## real-reviews.json

```json
[
  {
    "id": "us-0001",
    "text": "The review, word for word. Shorten only with an ellipsis (…), never reword.",
    "name": "Display name exactly as shown in the App Store",
    "where": "App Store, US",
    "stars": 5,
    "source_url": "https://apps.apple.com/…",
    "permission": true
  }
]
```

## real-comments.json

```json
[
  {
    "id": "tt-0001",
    "handle": "@their_handle",
    "comment": "Their comment, word for word.",
    "reply": "Our short, kind answer.",
    "source_url": "https://www.tiktok.com/…",
    "permission": true
  }
]
```

Set `"permission": true` only after the person said yes (a DM reply is enough). A human approves every post made from these.
