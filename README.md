# Сервис сокращения ссылок

Консольный проект на Java 17. Создаёт короткие коды для URL, ограничивает число переходов и удаляет ссылки по сроку действия.

## Запуск

Нужны JDK 17+ и Maven.

```bash
mvn clean verify
mvn exec:java
```

В IntelliJ IDEA можно запустить класс `dev.ariverix.shortener.Main`.

## Команды

| Команда | Что делает |
| --- | --- |
| `create <URL> [лимит]` | Создать ссылку |
| `open <код>` | Открыть URL в браузере |
| `list`, `info <код>` | Посмотреть свои ссылки |
| `limit <код> <число>` | Изменить лимит |
| `url <код> <URL>` | Изменить адрес |
| `delete <код>` | Удалить ссылку |
| `user`, `user new`, `user use <UUID>` | Работа с пользователями |
| `notices` | Уведомления |
| `help`, `exit` | Справка и выход |

Пример:

```text
create https://example.com 3
list
open <полученный_код>
notices
```

Код вида `short://...` используется внутри программы, это не публичный веб-адрес. Для открытия нужен браузер на компьютере.

## Как устроено

- `core` — ссылки, владельцы, лимиты, TTL.
- `infra` — файлы данных, генератор кодов и браузер.
- `cli` — консольные команды.
- `application.properties` — срок жизни, лимиты и период очистки.

Ссылки и UUID сохраняются в каталоге `data/`. Он не добавляется в Git. UUID используется для доступа к своим ссылкам без пароля.

## Проверка

`mvn test` запускает 36 тестов, `mvn verify` — тесты и Checkstyle. Та же проверка настроена в GitHub Actions.

Чтобы проверить истечение ссылки вручную, укажи в `application.properties` значения `ttl.seconds=10` и `cleanup.seconds=1`. Создай ссылку и через 10 секунд проверь `list` и `notices`.

## GitHub Actions — Skillfactory, ДЗ №1

В репозитории добавлен `.github/workflows/ci-cd.yml`, который выполняет:

1. **Push** в любую ветку, **pull request**, ручной запуск — компиляцию Java 17, 36 JUnit 5 тестов и Checkstyle (`mvn clean verify`).
2. **Кэширование зависимостей Maven** с помощью `actions/setup-java@v6` (`cache: maven`).
3. **Загрузку артефакта** `link-shortener-java17` с собранным JAR в разделе Actions → конкретный запуск → Artifacts.
4. **Публикацию релиза** с JAR в GitHub Releases при отправке тега вида `v1.0.0`. Перед публикацией обязателен успешный прогон сборки и тестов.

[Workflow](https://github.com/ariverix/java-final-project-skf/blob/main/.github/workflows/ci-cd.yml) · [Запуски GitHub Actions](https://github.com/ariverix/java-final-project-skf/actions/workflows/ci-cd.yml)

Все действия выполняются на `ubuntu-latest` с Temurin JDK 17. Для работы стандартного workflow дополнительных секретов не требуется.

## Docker / GHCR — Skillfactory, ДЗ №2

Тот же самостоятельный Java 17 Maven-проект, **без замены исходников или учебного примера**. `Dockerfile` реализует multistage build:

- **build:** `maven:3.9-eclipse-temurin-17` компилирует приложение, выполняет 36 тестов JUnit и Checkstyle через `mvn clean verify`.
- **runtime:** `eclipse-temurin:17-jre-jammy` содержит только JRE 17, готовый `/app/app.jar` и пустой каталог `/app/data`. Maven, JDK, тесты и исходный код в финальный образ не попадают. Приложение запускается не от root.
- Точка входа: `java -cp /app/app.jar dev.ariverix.shortener.Main`. По умолчанию запускается **консольная программа (CLI)**; порт открывать не требуется. HTTP-режим включается только аргументом `--http`.

### Автоматическая сборка и публикация

Один и тот же `.github/workflows/ci-cd.yml` выполняет сборку/тесты и, только после их успеха, `publish-container`: авторизация в GHCR через `GITHUB_TOKEN` с `packages: write`, Buildx, метки `docker/metadata-action`, сборка/push с `docker/build-push-action`. Публикация запускается на push в **main** и при тегах `v*`; pull request только тестируется.

**Registry:** GitHub Container Registry (GHCR)

**Имя:** `ghcr.io/ariverix/java-final-project-skf`

**Теги:** `latest` для main; `sha-<короткий SHA коммита>` для воспроизводимой версии; `v1.0.0` для тега версии (после создания соответствующего Git-тега).

После push CI делает **docker pull опубликованного образа из GHCR**, запускает его, создаёт ссылку, проверяет вывод CLI и повторно запускает контейнер с тем же Docker volume, подтверждая сохранение данных. Логи сохраняются в Actions Artifacts.

### Скачать и запустить образ

Установка Docker обязательна. После публикации проверьте видимость пакета в GitHub Packages: у **нового GHCR-пакета по умолчанию Private**, даже если репозиторий публичный. Чтобы разрешить анонимный pull, в настройках пакета смените visibility на Public. Иначе для pull нужен вход в GHCR с токеном, имеющим `read:packages`.

```bash
docker pull ghcr.io/ariverix/java-final-project-skf:latest
docker volume create shortener-data
docker run --rm -it --name shortener \
  -v shortener-data:/app/data \
  ghcr.io/ariverix/java-final-project-skf:latest
```

В открывшемся CLI введите `help`, `create https://example.org 3`, `list`, `exit`. Для неинтерактивной проверки:

```bash
printf 'create https://example.org 3\nlist\nexit\n' | \
  docker run --rm -i -v shortener-data:/app/data \
  ghcr.io/ariverix/java-final-project-skf:latest
```

Локальная сборка: `docker build -t link-shortener:local .` и `docker run --rm -it link-shortener:local`.

[Файл Dockerfile](https://github.com/ariverix/java-final-project-skf/blob/main/Dockerfile) · [Pipeline ci-cd.yml](https://github.com/ariverix/java-final-project-skf/blob/main/.github/workflows/ci-cd.yml) · [Запуски pipeline](https://github.com/ariverix/java-final-project-skf/actions/workflows/ci-cd.yml)

**Примечание по секретам:** `GITHUB_TOKEN` автоматически выдаётся GitHub Actions; личный токен в репозитории и PDF не хранится.

## Итоговый проект — полный CI/CD (до 17.01.2027)

**Workflow:** [`.github/workflows/final-project.yml`](https://github.com/ariverix/java-final-project-skf/blob/main/.github/workflows/final-project.yml).

### Результаты проверки 23.12.2026

В [запуске № 51301002955](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955) прошли [36 тестов и Checkstyle](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158475762651), [CodeQL](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158475762712), [Trivy](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158475762146), [Gitleaks](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158475762790), [публикация и HTTP E2E](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158476599155). Для E2E и деплоя использован один digest GHCR.

[Задание deploy-vm](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/job/158477035840) запустило на runner временную Ubuntu 24.04 под QEMU/KVM. Ansible подключился по SSH через 127.0.0.1:2222 к гостевой системе с собственным ядром и Docker Engine. Ключи создаются заново для каждого запуска. Хеши machine ID и boot ID гостя отличаются от хешей runner. После проверки гостевая машина удаляется.

| Проверка | Результат |
| --- | --- |
| Первый запуск deploy.yml | ok=10, changed=2, unreachable=0, failed=0 |
| Повтор deploy.yml | ok=10, changed=0, unreachable=0, failed=0. ID контейнера сохранился |
| verify.yml | health 200, создание 201, список 200. Проверены URL, короткий код и образ |

[Артефакт Ansible](https://github.com/ariverix/java-final-project-skf/actions/runs/51301002955/artifacts/17648542587) содержит статистику обоих запусков. Отдельный сценарий API создаёт запись после проверки идемпотентности.

[Chernov_CICD.pdf](https://github.com/ariverix/java-final-project-skf/blob/report/skillfactory-51301002955/Chernov_CICD.pdf) · [Сохранённый фрагмент лога](https://github.com/ariverix/java-final-project-skf/blob/report/skillfactory-51301002955/deploy-summary.txt)

### Этапы сборки

Последовательность на `push main`: параллельно запускаются `tests` (Maven/JUnit/Checkstyle, в том числе интеграционный тест API), `sast` (CodeQL Java), `sca` (Trivy, Maven dependency tree) и `secrets` (Gitleaks по всей доступной истории Git с `--all`). При ошибке любого обязательного шага публикация отменяется. После их успеха job `image` собирает multistage Docker-образ, публикует его в **GHCR** под версионным тегом `sha-xxxxxxx`, а также под `latest`, затем скачивает опубликованный образ и выполняет E2E через HTTP API: `GET /health`, `POST /api/links`, `GET /api/links`. Отчёты Maven, Trivy и E2E загружаются как Actions artifacts; CodeQL публикует результат в GitHub Code Scanning.

Для `pull_request` выполняются проверки, но нет публикации и деплоя. Для ручного `workflow_dispatch` выполняются проверки и сборка образа. Деплой допускается **только в main (push или workflow_dispatch)** и после успеха `image`. По умолчанию выполняется `deploy-vm`. При `DEPLOY_ENABLED=true` вместо неё выполняется `deploy` для постоянного сервера. При `DEPLOY_TAILSCALE=true` ему нужны секреты `TS_OAUTH_CLIENT_ID` и `TS_OAUTH_SECRET` и доступ тега `tag:skillfactory-ci` к SSH сервера.

### HTTP-режим приложения

Обычный `docker run IMAGE` по-прежнему запускает консольную программу (это необходимо для сохранения поведения двух домашних работ). Для постоянного сервера добавлен аргумент `--http`:

```bash
docker run --rm -d --name link-shortener-http -p 127.0.0.1:8080:8080 \
  -v java-link-shortener-data:/app/data \
  ghcr.io/ariverix/java-final-project-skf:latest --http
curl -fsS http://127.0.0.1:8080/health
curl -fsS -X POST --data-binary 'https://example.org' http://127.0.0.1:8080/api/links
curl -fsS http://127.0.0.1:8080/api/links
```

Этот HTTP-адаптер предназначен для учебного E2E и ограниченного доступа через SSH-туннель. **Не публикуйте порт 8080 в Интернет:** упрощённый API не предусматривает авторизацию.

### Удалённый Ansible-деплой

Для проекта нужна отдельная Ubuntu Server 24.04 x86_64. С машины GitHub Actions должен быть доступен SSH на порту 22, а с самой ВМ — HTTPS к GHCR. Порт 8080 доступен только на loopback сервера. На ВМ не ставится GitHub runner.

#### Подключение чистой учебной ВМ

1. Проверьте отпечаток SSH-ключа ВМ через консоль провайдера. С доверенной рабочей машины (Linux или WSL) войдите по ключу администратором и убедитесь, что работает `sudo -n true`. При первом подключении сверьте отпечаток перед добавлением в `known_hosts`.
2. На рабочей машине нужны Bash, OpenSSH и авторизованный GitHub CLI с доступом к настройкам этого репозитория. Из корня актуального `main` выполните следующую команду, заменив пример на адрес выделенной ВМ.

```bash
bash ansible/connect.sh admin@vm.example.org
```

[connect.sh](ansible/connect.sh) проверяет ключ сервера через уже доверенный SSH-сеанс и создаёт отдельную пару Ed25519 во временном каталоге. [prepare-host.sh](ansible/prepare-host.sh) устанавливает Docker Engine, Python 3, requests и создаёт пользователя со случайным именем, которое хранится на ВМ в закрытом каталоге и в GitHub Secrets. Группа docker даёт права уровня root, поэтому для этой работы используйте отдельную учебную ВМ. Скрипт не меняет существующий неуправляемый аккаунт с тем же именем.

Сначала скрипт отключает деплой и проверяет SSH под новым пользователем и скачивание публичного образа на ВМ. Затем передаёт в GitHub Actions через stdin четыре секрета окружения `production` и удаляет локальную временную копию ключа при выходе. Для нового окружения разрешена только ветка `main`. Если окружение уже существует, проверьте его правила доступа до подключения.

| Секрет | Содержимое |
| --- | --- |
| `DEPLOY_HOST` | DNS-имя или IPv4 учебной ВМ |
| `DEPLOY_USER` | Пользователь деплоя |
| `DEPLOY_SSH_KEY` | Закрытый ключ для входа на ВМ |
| `DEPLOY_KNOWN_HOSTS` | Доверенная запись OpenSSH для этого хоста |

Только после проверки всех четырёх имён скрипт включает **репозиторную** переменную `DEPLOY_ENABLED=true` и запускает [final-project.yml](.github/workflows/final-project.yml) в `main`. Повторное подключение этим скриптом заменяет ключ учебного пользователя. Для обычного обновления нужен только push или Run workflow. При ошибке подготовки проверьте её причину до включения деплоя.

#### Что проверяет Actions

- Оба workflow публикуют теги `sha-<7 символов коммита>` и `latest`. Чтобы исключить гонку с ДЗ №2, итоговый workflow передаёт в E2E и Ansible одну и ту же ссылку `ghcr.io/ariverix/java-final-project-skf@sha256:…` из результата Buildx. E2E скачивает её с пустым Docker config, без входа в GHCR.
- [run-deploy.sh](ansible/run-deploy.sh) создаёт временную конфигурацию SSH с проверкой ключа хоста. В inventory остаётся только псевдоним `target`. [Пример inventory](ansible/inventory.example.ini) используется для проверки синтаксиса.
- [deploy.yml](ansible/deploy.yml) сравнивает хеши machine ID и boot ID с runner, создаёт том, запускает контейнер с `--http` и ждёт HTTP 200 с телом `ok`. Второй запуск с тем же digest должен вернуть `changed=0 unreachable=0 failed=0` и тот же ID контейнера.
- [verify.yml](ansible/verify.yml) на сервере сверяет ID образа и digest, том и привязку порта. Для каждого прогона создаётся отдельная тестовая ссылка. После POST (201) проверяется точное совпадение короткого кода и URL в ответе GET (200). Эта запись создаётся отдельно от двух запусков деплоя.

В [списке запусков](https://github.com/ariverix/java-final-project-skf/actions/workflows/final-project.yml) откройте конкретный запуск и проверьте **статус выбранного задания deploy-vm или deploy** и артефакт `ansible-deployment-report`. Взаимоисключающие задания проверяются по отдельности. `skipped` у невыбранного варианта ожидаем. Для ручной проверки откройте туннель под своей административной учётной записью, затем в другом терминале выполните `curl -fsS http://127.0.0.1:18080/health`.

```bash
ssh -N -L 18080:127.0.0.1:8080 admin@vm.example.org
```
