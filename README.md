# AAB Converter Server

HTTP сервер для конвертации `AAB` → `APKS`/`universal.apk` с использованием `bundletool`.

## Возможности
- Загрузка `.aab` и сборка:
  - APKS (split‑набор)
  - universal.apk (один файл)
- Опциональная подпись `universal.apk` (debug keystore по умолчанию)

## Требования
- Java 11+ (`java -version`)
- Node.js 18+

## Установка
```bash
cd server-aab-converter
npm install
# загрузить bundletool
bash ./scripts/get-bundletool.sh 1.15.6
# создать рабочие каталоги
mkdir -p bundletool work keystore
# сгенерировать debug keystore (если нет)
keytool -genkey -v -keystore keystore/debug.keystore -storepass android \
  -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=Android Debug,O=Android,C=US"
```

Создайте файл `.env` (пример значений):
```ini
PORT=8080
BUNDLETOOL_JAR=./bundletool/bundletool-all-1.15.6.jar
WORK_DIR=./work
SIGNING_ENABLED=true
KEYSTORE_PATH=./keystore/debug.keystore
KEY_ALIAS=androiddebugkey
KEYSTORE_PASSWORD=android
KEY_PASSWORD=android
```

## Запуск
```bash
npm start
# или в dev-режиме
npm run dev
```

## API
### POST /convert
Форма `multipart/form-data`:
- `file` — AAB (обязателен)
- `mode` — `universal` (по умолчанию) или `splits`

Ответ:
- `mode=universal` → `application/vnd.android.package-archive` (файл `universal.apk`)
- `mode=splits` → `application/octet-stream` (файл `output.apks`)

Пример curl:
```bash
curl -fSL -X POST http://localhost:8080/convert \
  -F "mode=universal" -F "file=@app.aab" \
  -o universal.apk
```

## Docker
```bash
docker build -t aab-converter:latest .
# примонтировать bundletool/keystore из хоста
docker run --rm -p 8080:8080 \
  -v $(pwd)/bundletool:/app/bundletool \
  -v $(pwd)/keystore:/app/keystore \
  -e BUNDLETOOL_JAR=/app/bundletool/bundletool-all-1.15.6.jar \
  aab-converter:latest
```

## Развёртывание на VPS (рядом с футбольным сервером)

См. **[deploy/README-RU.md](deploy/README-RU.md)** — установка на `127.0.0.1:8081` и nginx-префикс `/aab/` без изменения других сервисов.

```bash
sudo bash deploy/install-on-server.sh
```

## Systemd (пример)
Создайте `/etc/systemd/system/aab-converter.service`:
```ini
[Unit]
Description=AAB Converter Server
After=network.target

[Service]
WorkingDirectory=/root/server-aab-converter
ExecStart=/usr/bin/node src/index.js
EnvironmentFile=/root/server-aab-converter/.env
Restart=always
User=www-data
Group=www-data

[Install]
WantedBy=multi-user.target
```
```bash
sudo systemctl daemon-reload
sudo systemctl enable --now aab-converter
```

## Примечания
- Для `mode=splits` `output.apks` подписывается автоматически (bundletool требует подпись). Для `mode=universal` APK будет подписан, если `SIGNING_ENABLED=true` и задан keystore.








