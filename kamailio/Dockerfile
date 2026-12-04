FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      kamailio kamailio-tls-modules gettext-base ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY kamailio.cfg.tpl /etc/kamailio/kamailio.cfg.tpl
COPY tls.cfg /etc/kamailio/tls.cfg
CMD ["sh", "-c", "envsubst '${TRUNK_PROTO} ${TRUNK_PORT}' < /etc/kamailio/kamailio.cfg.tpl > /etc/kamailio/kamailio.cfg && exec kamailio -DD -E -f /etc/kamailio/kamailio.cfg"]
