# Small, official base image with a pinned major version
FROM node:22-alpine

WORKDIR /app

# Copy only what the app needs, owned by the unprivileged "node" user
COPY --chown=node:node package.json server.js ./

# Never run as root inside the container
USER node

ENV NODE_ENV=production \
    PORT=3000

EXPOSE 3000

CMD ["node", "server.js"]
