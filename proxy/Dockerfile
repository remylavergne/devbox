FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends squid && rm -rf /var/lib/apt/lists/*
RUN install -d -m 0755 -o proxy -g proxy /var/log/squid \
    && touch /var/log/squid/access.log /var/log/squid/cache.log \
    && chown proxy:proxy /var/log/squid/access.log /var/log/squid/cache.log
COPY --chmod=755 entrypoint /usr/local/bin/proxy-entrypoint
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/proxy-entrypoint"]
