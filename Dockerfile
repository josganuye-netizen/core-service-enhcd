FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
ENV PORT=3000 API_PASSWORD=noobzvpns KEY_SALT="" CF_TOKEN=""

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl unzip bash procps psmisc iproute2 libatomic1 openssl nginx haproxy jq socat \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/haproxy /etc/haproxy/certs /etc/noobzvpns /etc/xray /var/log/nginx

RUN curl -fsSL -o /usr/local/bin/cloudflared https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 \
    && chmod +x /usr/local/bin/cloudflared \
    && ln -sf /usr/local/bin/cloudflared /usr/bin/cloudflared

RUN curl -fsSL -o /tmp/xray.zip https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip \
    && unzip -q /tmp/xray.zip xray geoip.dat geosite.dat -d /usr/local/bin/ \
    && chmod +x /usr/local/bin/xray \
    && rm -f /tmp/xray.zip

RUN openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout /tmp/hap.key -out /tmp/hap.crt -subj "/CN=localhost" \
    && cat /tmp/hap.crt /tmp/hap.key > /etc/haproxy/certs/hap.pem \
    && rm -f /tmp/hap.key /tmp/hap.crt

COPY noobzvpns-api.gz /etc/noobzvpns/noobzvpns-api.gz
RUN gunzip /etc/noobzvpns/noobzvpns-api.gz && chmod +x /etc/noobzvpns/noobzvpns-api
COPY preset/ /etc/noobzvpns/

WORKDIR /app
COPY start.sh /app/start.sh
COPY ssh_ws.py /root/ssh_ws.py
COPY haproxy.cfg /etc/haproxy/haproxy.cfg
RUN chmod +x /app/start.sh
CMD ["/app/start.sh"]
