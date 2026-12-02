# 只用官方 Node 镜像，不装任何 npm 依赖（后端零依赖）
FROM node:20-alpine

WORKDIR /app
COPY package.json ./
COPY server.js core.js github-store.js local-store.js ./

ENV STORAGE=local \
    DATA_DIR=/data \
    PORT=8080 \
    NODE_ENV=production

EXPOSE 8080
VOLUME ["/data"]

CMD ["node", "server.js"]
