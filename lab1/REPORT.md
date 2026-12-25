# Лаба 1. nginx

Матюшичева Ангелина Константиновна, ИСУ 466665

Репозиторий: https://github.com/Angeli-an/devops_labss (папка `lab1`)

## Что я делала

Взяла свои «Мои заметки» из лабы 0 и поставила перед ними nginx. Он принимает все запросы: страницу отдаёт сам, а `/api` делит между двумя копиями бэкенда. В бэкенд я добавила порт из переменной `PORT` и заголовок `X-Instance`, чтобы было видно, кто ответил. 

## Установка nginx

Это оказалось самым нервным. Homebrew предупредил, что для Intel x86_64 готовых сборок больше нет и всё будет собираться из исходников. Один раз сборка `openssl@4` упала с ошибкой компилятора, но в итоге nginx 1.31.11 установился.

![Homebrew собирается строить nginx из исходников](screenshots/1-nginx-install.png)
*Рис. 1. Homebrew собирается строить nginx из исходников*

## Окружение и сертификат

Поставила зависимости Python, сделала самоподписанный сертификат и пароль для `/admin`.

![Виртуальное окружение и зависимости](screenshots/2-venv.png)
*Рис. 2. Виртуальное окружение и зависимости*

![Сертификат и файл htpasswd](screenshots/3-cert.png)
*Рис. 3. Сертификат и файл htpasswd*

## Два бэкенда

Запустила две копии в разных окнах терминала: на портах 8001 и 8002. База у них общая.

![backend-1 на порту 8001](screenshots/4-backend-1.png)
*Рис. 4. backend-1 на порту 8001*

![backend-2 на порту 8002](screenshots/5-backend-2.png)
*Рис. 5. backend-2 на порту 8002*

## Запуск nginx

`nginx -t` сказал, что конфиг в порядке, а запуск выдал `Address already in use`. Через `lsof` выяснилось, что порты 80 и 443 занял мой же nginx, запущенный раньше. Хватило `-s reload`.

![Проверка конфига, занятые порты, reload и редирект](screenshots/6-nginx.png)
*Рис. 6. Проверка конфига, занятые порты, reload и редирект*

## Конфиг

```nginx
worker_processes 1;
pid logs/nginx.pid;
error_log logs/error.log;
events {}

http {
    types { text/html html; text/css css; application/javascript js; }
    charset utf-8;
    access_log logs/access.log;
    client_body_temp_path logs/body;
    proxy_temp_path logs/proxy;

    # не больше 5 запросов в секунду с одного IP
    limit_req_zone $binary_remote_addr zone=api:10m rate=5r/s;

    # две копии бэкенда, по очереди
    upstream backend {
        server 127.0.0.1:8001 max_fails=1 fail_timeout=10s;
        server 127.0.0.1:8002 max_fails=1 fail_timeout=10s;
    }

    # весь HTTP уходит на HTTPS
    server {
        listen 80 default_server;
        return 301 https://$host$request_uri;
    }

    ssl_certificate     certs/server.crt;
    ssl_certificate_key certs/server.key;

    # незнакомый домен: закрываем соединение
    server {
        listen 443 ssl default_server;
        return 444;
    }

    server {
        listen 443 ssl;
        server_name lab.test;
        root frontend;
        error_page 404 /404.html;

        location / {
            index index.html;
        }

        location /api {
            limit_req zone=api burst=5 nodelay;
            limit_req_status 429;
            proxy_pass http://backend;
            proxy_set_header Host $host;
            proxy_next_upstream error timeout http_502 http_503;
        }

        location = /docs { return 301 /docs/; }
        location /docs/ {
            alias docs/;
            index index.html;
        }

        location /admin {
            auth_basic "Admin";
            auth_basic_user_file htpasswd;
            index index.html;
        }
    }

    server {
        listen 443 ssl;
        server_name second.test;
        root second;
    }
}
```

## Проверки

Скрипт `check.sh`:

```bash
#!/bin/bash
# запуск: ./check.sh  (nginx и оба бэкенда уже работают)
C="curl -sk --resolve lab.test:443:127.0.0.1 --resolve second.test:443:127.0.0.1 --resolve lab.test:80:127.0.0.1 --resolve alien.test:443:127.0.0.1"
code() { $C -o /dev/null -w '%{http_code}' "$@"; }

echo "== 1. редирект с HTTP"; $C -I http://lab.test/ | grep -E 'HTTP|Location'

echo "== 2. балансировка"
for i in 1 2 3 4; do $C -D - -o /dev/null https://lab.test/api/notes | grep -i x-instance; sleep 0.3; done

echo "== 3. alias /docs"; $C https://lab.test/docs/ | grep h1

echo "== 4. виртуальные хосты"
$C https://second.test/ | grep h1
echo "second.test/admin/ -> $(code https://second.test/admin/)"
echo "alien.test -> $(code https://alien.test/) (000 = соединение закрыто)"

echo "== 5. своя 404"; echo "код $(code https://lab.test/nothing)"; $C https://lab.test/nothing | grep h1

echo "== 6. /admin"
echo "без пароля: $(code https://lab.test/admin)"
echo "с паролем: $(code -u admin:secret https://lab.test/admin/)"

echo "== 7. флуд"
for i in $(seq 30); do code https://lab.test/api/notes; echo; done | sort | uniq -c
sleep 3

echo "== 8. гасим backend-1"
lsof -ti tcp:8001 -sTCP:LISTEN | xargs kill; sleep 1
for i in 1 2 3 4; do
  $C -D - -o /dev/null https://lab.test/api/notes | grep -iE '^HTTP|x-instance'; sleep 0.3
done
```

![Запуск check.sh](screenshots/7-check.png)
*Рис. 7. Запуск check.sh*

![Вывод из файла и добавление доменов в /etc/hosts](screenshots/8-hosts.png)
*Рис. 8. Вывод из файла и добавление доменов в /etc/hosts*

![Файл check-output.txt целиком](screenshots/9-output.png)
*Рис. 9. Файл check-output.txt целиком*

Вывод текстом:

```text
== 1. редирект с HTTP
HTTP/1.1 301 Moved Permanently
Location: https://lab.test/
== 2. балансировка
X-Instance: backend-1
X-Instance: backend-2
X-Instance: backend-1
X-Instance: backend-2
== 3. alias /docs
<h1>Документация из отдельной папки</h1>
== 4. виртуальные хосты
<h1>Это второй проект</h1>
second.test/admin/ -> 404
alien.test -> 000 (000 = соединение закрыто)
== 5. своя 404
код 404
<h1>404: такой страницы тут нет</h1>
== 6. /admin
без пароля: 401
с паролем: 200
== 7. флуд
  10 200
  20 429
== 8. гасим backend-1
HTTP/1.1 200 OK
X-Instance: backend-2
HTTP/1.1 200 OK
X-Instance: backend-2
HTTP/1.1 200 OK
X-Instance: backend-2
HTTP/1.1 200 OK
X-Instance: backend-2
```

## Что получилось

| Проверка | Результат |
|---|---|
| HTTP | редирект 301 на HTTPS |
| `/api` | копии отвечают по очереди |
| `/docs` | отдаётся из отдельной папки через `alias` |
| домены | у `second.test` только своя страница, чужой домен получает разрыв соединения |
| несуществующая страница | своя 404 |
| `/admin` | 401 без пароля, 200 с паролем |
| 30 запросов подряд | 10 прошли, 20 получили 429 |
| `backend-1` выключен | все запросы получают 200 от `backend-2` |

Главное: сайт пережил падение половины бэкенда. nginx не смог достучаться до первой копии и отправил запросы на вторую.
