# node:12 is end of life; use a supported LTS on a small base image
FROM node:24-alpine

WORKDIR /nodeapp

# Install dependencies first so this layer is cached between builds
COPY nodeapp/package*.json ./
RUN npm install --omit=dev && npm cache clean --force

COPY nodeapp/ ./

# Don't run the app as root
USER node

EXPOSE 3000
CMD ["node", "app.js"]
