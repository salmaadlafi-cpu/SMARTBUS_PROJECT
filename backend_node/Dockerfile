FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm install --omit=dev

COPY server.js ./
COPY routes ./routes
COPY middleware ./middleware
COPY config ./config
COPY models ./models
COPY seed ./seed
COPY scripts ./scripts
COPY db ./db

EXPOSE 3000

CMD ["npm", "start"]
