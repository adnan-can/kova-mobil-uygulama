FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    ca-certificates \
    curl \
    && rm -rf /var/lib/apt/lists/* \
    && pip install --no-cache-dir -U yt-dlp

WORKDIR /app
COPY server.py /app/server.py
COPY web /app/web

ENV KOVA_QUIET=0
EXPOSE 8765

CMD ["python3", "server.py"]
