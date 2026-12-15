FROM python:3 AS builder
WORKDIR /docs
COPY . /docs/
RUN pip install mkdocs mkdocs-material
RUN mkdocs build

FROM nginx/nginx-unprivileged:1.31.11-alpine-slim@sha256:9a8911e851d2d43483d4972312b9b46da6f05afb5ac5d28e77ddcf0710d829dc
COPY --from=builder /docs/site /usr/share/nginx/html
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]