FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends libfontconfig1 mariadb-client && rm -rf /var/lib/apt/lists/*
COPY build/godot /usr/local/bin/godot
RUN \
    echo '8d106cbe6144c2dc7e881d61d2429c1a8a76e6b22ef48bd5e48dcf934953f71e  /usr/local/bin/godot' | sha256sum -c - && \
    chmod +x /usr/local/bin/godot && mkdir /data && chown 10001 /data
WORKDIR /arena
LABEL com.docker.compose.project="ironclad-3d" com.docker.compose.service="arena"
COPY server/ ./
COPY shared/ shared/
COPY plugins/ plugins/
RUN chmod -R a+rX /arena
ENV HOME=/data DATA_DIR=/data
USER 10001
ENTRYPOINT ["godot","--headless","--path","/arena"]
