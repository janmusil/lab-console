FROM docker.io/library/nginx:1.27-alpine

# Terminal (ttyd) endpoint of the database host - set in podman-compose.yml.
# The web app starts even if this host does not exist yet.
ENV TERMINAL_HOST=informix-db \
    TERMINAL_PORT=7681 \
    NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1

COPY templates/default.conf.template /etc/nginx/templates/default.conf.template
COPY public/ /usr/share/nginx/html/

# Lab material is NOT baked in: mount a host folder here (one sub-folder per lab)
RUN mkdir -p /labs
VOLUME ["/labs"]

EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
