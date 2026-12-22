FROM debian:trixie-slim

RUN --mount=type=bind,source=install_script.sh,target=/mnt/docker/install_script.sh \
    bash /mnt/docker/install_script.sh

SHELL ["/bin/bash", "-c"]

VOLUME ["/data/data"]

COPY ./project/ /data/project/

COPY ./entrypoint.sh /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
