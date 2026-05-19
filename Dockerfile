FROM node:20-bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends openjdk-17-jre-headless curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY package.json ./
RUN npm install --omit=dev

COPY src ./src
COPY scripts ./scripts

RUN mkdir -p bundletool work keystore \
    && bash scripts/get-bundletool.sh 1.15.6 \
    && keytool -genkey -v -keystore keystore/debug.keystore -storepass android \
        -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US" || true

ENV PORT=8080
ENV WORK_DIR=/app/work
ENV BUNDLETOOL_JAR=/app/bundletool/bundletool-all-1.15.6.jar
ENV SIGNING_ENABLED=true
ENV KEYSTORE_PATH=/app/keystore/debug.keystore
ENV KEY_ALIAS=androiddebugkey
ENV KEYSTORE_PASSWORD=android
ENV KEY_PASSWORD=android

EXPOSE 8080
CMD ["node", "src/index.js"]
