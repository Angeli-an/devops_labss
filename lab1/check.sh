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
