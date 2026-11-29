# Frontend

Static single-page application for the Platform in a Box demo. Served by nginx
on port `8080` as UID `101`; nginx exposes `GET /healthz` for probes.

## Local development

Open `src/index.html` in a browser, or serve it with any static server:

```bash
cd apps/frontend/src
python -m http.server 8080
```

The app reads `window.API_BASE` once at page load. Set it before the script runs
(for example in a pre-load snippet or injected script), then reload the page if
you change it in the browser console. Docker compose does not configure a proxy
or `API_BASE`, so API calls go to the same origin by default.

## Docker

```bash
docker build -t platformbox-frontend:dev apps/frontend
docker run --rm -p 8080:8080 platformbox-frontend:dev
```
