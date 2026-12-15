# Olto GitHub Action

Uploads your build to Olto, so the demo environment for this repo can update to the new commit.

Early version, for testing. The API it calls is not live yet.

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    permissions: { id-token: write, contents: read }
    steps:
      - uses: actions/checkout@v4
      - run: npm ci && npm run build
      - uses: pranavAtOlto/action@v0
        with: { path: dist }
```

- **No secrets.** The action proves which repo and commit it runs for with GitHub's OIDC token. Olto accepts it only for repos connected through the Olto GitHub App.
- **Your pipeline does not fail** if Olto is down. Set `fail-on-error: 'true'` to change that.
- Use `image: myapp:${{ github.sha }}` instead of `path` to upload a Docker image.
