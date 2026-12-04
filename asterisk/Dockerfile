FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends asterisk \
    && rm -rf /var/lib/apt/lists/*
COPY pjsip.conf extensions.conf modules.conf /etc/asterisk/
CMD ["asterisk", "-f", "-vvv"]
