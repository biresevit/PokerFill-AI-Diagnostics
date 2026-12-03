FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
# scripts/vendor_backoffice.py fetches vendor/ before the build.
COPY startup.sh ./
COPY src src
COPY web web
COPY vendor vendor
ARG REVISION=development
RUN printf '{"revision":"%s"}' "$REVISION" > release.json && python -m compileall -q src vendor
USER nobody
EXPOSE 8000
CMD ["sh", "startup.sh"]
