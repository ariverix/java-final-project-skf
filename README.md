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

Последовательность на `push main`: параллельно запускаются `tests` (Maven/JUnit/Checkstyle, в том числе интеграционный тест API), `sast` (CodeQL Java), `sca` (Trivy, Maven dependency tree) и `secrets` (Gitleaks). При ошибке любого обязательного шага публикация отменяется. После их успеха job `image` собирает multistage Docker-образ, публикует его в **GHCR** под версионным тегом `sha-xxxxxxx`, а также под `latest`, затем скачивает опубликованный образ и выполняет E2E через HTTP API: `GET /health`, `POST /api/links`, `GET /api/links`. Отчёты Maven, Trivy и E2E загружаются как Actions artifacts; CodeQL публикует результат в GitHub Code Scanning.

Для `pull_request` выполняются проверки, но нет публикации и деплоя. Для ручного `workflow_dispatch` выполняются проверки и сборка образа. Деплой допускается **только в main (push или workflow_dispatch)** и после успеха `image`, когда задана переменная GitHub Actions **`DEPLOY_ENABLED=true`**.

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

**Playbook:** [`ansible/deploy.yml`](https://github.com/ariverix/java-final-project-skf/blob/main/ansible/deploy.yml), шаблон inventory: [`ansible/inventory.example.ini`](https://github.com/ariverix/java-final-project-skf/blob/main/ansible/inventory.example.ini).

Отдельный Linux-сервер или ВМ **должен быть доступен по SSH**, иметь Docker Engine и Python 3. Удалённый пользователь должен иметь право выполнять Docker-команды. Деплой не выполняется внутри GitHub Actions runner: Ansible подключается к независимому серверу из GitHub Actions.

GitHub Secrets, необходимые для настоящего деплоя: `DEPLOY_HOST` (адрес), `DEPLOY_USER` (имя пользователя), `DEPLOY_SSH_KEY` (приватный SSH-ключ), `DEPLOY_KNOWN_HOSTS` (заранее проверенная запись доверенного SSH host key). В GitHub Actions Variables задаётся `DEPLOY_ENABLED=true`. Не добавляйте секреты в код или inventory.

Ansible создаёт постоянный Docker volume, запускает контейнер по точному `sha256`-digest образа, полученному после сборки и проверенному E2E, связывает `127.0.0.1:8080` удалённого Linux с портом `8080` контейнера и проверяет `GET /health`. GitHub Actions **повторно запускает тот же playbook**, проверяет `changed=0 failed=0` и сохраняет итоговый отчёт. После второго прогона отдельный [`ansible/verify.yml`](ansible/verify.yml) на удалённом сервере проверяет Docker-контейнер, digest, HTTP health и создание/получение тестовой ссылки. Создание тестовой ссылки изменяет данные намеренно и вынесено за пределы проверки идемпотентности. При выключенном `DEPLOY_ENABLED` job `deploy` будет **skipped**; при включении без обязательных секретов job завершится ошибкой, это не считается доказательством развёртывания.

**Тег образа:** `ghcr.io/ariverix/java-final-project-skf:sha-<семь символов SHA>` — позволяет определить версию коммита. Теги могут быть перезаписаны; для деплоя применяется только digest, исключающий гонку с workflow ДЗ №2. `latest` используется только как дополнительный удобный тег.

Внешний доступ к работающему контейнеру допускается через SSH-туннель, например `ssh -L 8080:127.0.0.1:8080 user@server` и локальный `curl http://127.0.0.1:8080/health`.
