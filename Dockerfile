FROM caddy:builder AS builder

COPY patches /opt/caddy-patches/patches
COPY scripts/prepare-alidns.sh /opt/caddy-patches/scripts/prepare-alidns.sh
RUN /opt/caddy-patches/scripts/prepare-alidns.sh /opt/alidns

RUN xcaddy build \
    --replace github.com/libdns/alidns=/opt/alidns \
    --with github.com/caddy-dns/alidns \
    --with github.com/caddy-dns/cloudflare \
    --with github.com/caddy-dns/tencentcloud \
    --with github.com/ueffel/caddy-brotli

FROM caddy:latest

COPY --from=builder /usr/bin/caddy /usr/bin/caddy
