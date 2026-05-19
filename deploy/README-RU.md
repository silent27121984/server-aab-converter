# Развёртывание AAB-конвертера на сервере (рядом с футбольным сервером)

Конвертер **не занимает** порты 80/443 и **не меняет** существующие `location` футбола.  
Работает только на `127.0.0.1:8082` (порт **8081 занят футбольным API**), снаружи — **`/aab/`** через nginx.

## Схема

```
Телефон (EasyApkTool)
    → http://81.177.135.132/aab/convert
        → nginx (общий с футболом)
            → 127.0.0.1:8082/convert  (отдельный systemd-сервис)
```

Футбольный API/агент продолжают работать как раньше.

## Быстрая установка на сервере

1. Папка на сервере: **`/root/server-aab-converter`**
2. Установка:

```bash
cd /root/server-aab-converter
sudo bash deploy/install-on-server.sh
```

3. В **существующий** `server { ... }` блок nginx (тот же, что отдаёт футбол или главный сайт) добавьте **одну строку**:

```nginx
include /etc/nginx/snippets/easyapktool-aab.conf;
```

4. Проверка и перезагрузка nginx:

```bash
sudo nginx -t && sudo systemctl reload nginx
curl -s http://127.0.0.1:8082/health
curl -s http://127.0.0.1/aab/health   # через nginx (после добавления location)
```

## Docker (альтернатива)

```bash
cd server-aab-converter
bash scripts/get-bundletool.sh 1.15.6
# keystore/debug.keystore — см. README в корне server-aab-converter
docker compose up -d --build
```

Порт **только localhost:8081** — дальше тот же `include` в nginx.

## Проверка конвертации

```bash
curl -fSL -X POST http://127.0.0.1/aab/convert \
  -F "mode=universal" -F "file=@test.aab" -o universal.apk
```

## Логи

```bash
journalctl -u aab-converter -f
```

## Удаление (если снова не нужен)

```bash
sudo systemctl disable --now aab-converter
sudo rm /etc/systemd/system/aab-converter.service /etc/nginx/snippets/easyapktool-aab.conf
# убрать include из server { }
sudo nginx -t && sudo systemctl reload nginx
```

Футбольные сервисы при этом не трогаются.
