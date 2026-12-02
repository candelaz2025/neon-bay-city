# Neon Bay City online server (web build + WebSocket rooms)
FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY server.js ./
COPY tools ./tools
COPY public ./public
# pre-compress the 40 MB wasm / pck once at build time (Brotli + gzip)
RUN node server.js --precompress-only
EXPOSE 8080
CMD ["node", "server.js"]
