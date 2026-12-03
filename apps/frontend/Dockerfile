FROM nginxinc/nginx-unprivileged:1.27-alpine

USER 101

COPY --chown=101:101 nginx.conf /etc/nginx/conf.d/default.conf
COPY --chown=101:101 index.html app.js styles.css /usr/share/nginx/html/

EXPOSE 8080
