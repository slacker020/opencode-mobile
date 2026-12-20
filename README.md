# OpenCode Mobile

Мобильный клиент для OpenCode V2: чат с ИИ-агентом, инструменты, разрешения, формы и изменения файлов - с телефона. Работает как PWA (устанавливается на iPhone/Android из браузера) и как нативное iOS-приложение через Capacitor.

Главное: приложению **не нужен компьютер**. Сервер OpenCode живёт в облаке (Render, Docker, VPS), а телефон подключается к нему по HTTPS. На свежем облачном сервере сразу доступны бесплатные модели OpenCode (DeepSeek V4.1 Flash Free, Big Pickle и другие) - ключи и аккаунты не обязательны.

- **Нативное iOS-приложение (SwiftUI, без WebView)**: https://github.com/slacker020/opencode-mobile/releases/download/v1.0.0/OpenCodeNative-unsigned.ipa
- PWA: https://slacker020.github.io/opencode-mobile/
- iOS-обёртка Capacitor (запасной вариант): workflow «iOS build (unsigned .ipa)» → артефакт `OpenCodeMobile-unsigned-ipa`
- Облачный сервер в один клик: https://render.com/deploy?repo=https://github.com/slacker020/opencode-mobile

## Как пользоваться без компьютера

1. Откройте PWA на iPhone в Safari: https://slacker020.github.io/opencode-mobile/ → «Поделиться» → «На экран "Домой"». Приложение появится как обычное.
2. Разверните сервер в облаке: нажмите «Развернуть сервер в облаке (Render)» на экране подключения (или ссылку выше), войдите через GitHub, задайте `OPENCODE_PASSWORD` (придумайте пароль) и нажмите Apply. Через 2-3 минуты Render выдаст адрес вида `https://opencode-cloud-xxxx.onrender.com`.
3. В приложении вставьте этот адрес в поле «Ссылка сопряжения или адрес сервера», введите пароль из шага 2 и нажмите «Подключиться».
4. Готово: выберите проект, напишите сообщение. Бесплатные модели уже доступны. Свой ключ провайдера можно добавить кнопкой «Модель» → «Подключить модель» → выбрать провайдера (OpenRouter, Gemini, Anthropic, OpenAI, DeepSeek и др.) → вставить ключ.

Особенности бесплатного тарифа Render: сервис засыпает после 15 минут без запросов и просыпается ~30-60 секунд при первом обращении; диск временный, поэтому после перезапуска история сессий может очиститься. Для постоянного хранения включите платный диск/план Render или разверните Docker-образ на своём VPS (см. ниже).

## Возможности приложения

- Подключение по одноразовой ссылке `opencode pair` или по адресу сервера и паролю (Basic auth, как у официального API).
- Проекты и сессии: переключение проектов, список последних 50 сессий проекта, создание, удаление.
- Папки: выбор рабочей папки прямо на сервере (обзор директорий, переход вверх/внутрь), создание новых папок (`mkdir` через API сервера), выбор папки как рабочего пространства агента.
- Нативное приложение `native-ios/`: SwiftUI + URLSession + SSE (без WebView), Keychain для пароля, системные меню/листы, разрешения, выбор модели и агента, Markdown с блоками кода, карточки инструментов, обзор и создание папок. Сборка: workflow «iOS native build (SwiftUI .ipa)», bundle id `io.github.slacker020.opencodenative`, iOS 16+.
- Чат в реальном времени: SSE-поток, текст, свёрнутые размышления, карточки инструментов с входом/результатом, остановка выполнения, отправка сообщений «вдогонку».
- Разрешения: всплывающая панель «Разрешить / Всегда разрешать / Отклонить» по событиям `permission.asked`.
- Формы: строки, числа, флажки, выпадающие списки, множественный выбор, условные поля.
- Модели и агенты: выбор модели и варианта (low/high/max и т.п.), агента (Build, Plan и др.), подключение провайдеров по API-ключу и **вход по подписке через OAuth** (OpenAI ChatGPT Plus/Pro, GitHub Copilot, OpenCode Go/Console, xAI SuperGrok, Google AI Ultra).
- Подписки: «Сервер и настройки» → «Провайдеры и подписки» → провайдер → способ входа. Для device-потока приложение показывает код и кнопку открытия страницы входа и само ждёт подтверждения; для ChatGPT можно вставить адрес страницы после входа (поле «Завершить вход»).
- Вложения: фото и файлы с телефона (до 12 МБ на файл, до 16 МБ суммарно).
- Изменения файлов: просмотр diff по сессии (кнопка в верхней панели).
- Markdown: заголовки, списки, таблицы, цитаты, код с кнопкой «Копировать», безопасный рендер (HTML экранируется).
- Тёмная тема, учёт safe-area iPhone, офлайн-оболочка через service worker.

## Локальный запуск и разработка

```bash
npm install
npm start          # http://localhost:4173 (и адрес в локальной сети)
```

Сервер для теста: `opencode serve --hostname 0.0.0.0 --port 4096` с переменной `OPENCODE_PASSWORD`, либо `opencode pair` для одноразовой ссылки. В приложении укажите `http://<ip>:4096` и пароль либо вставьте ссылку сопряжения.

Структура:

- `www/` - PWA: `index.html`, `app.css`, `app.js`, `api.js` (HTTP/SSE-клиент), `md.js` (Markdown), `sw.js`, `manifest.webmanifest`, `icons/`.
- `ios/` - проект Capacitor 9 (Swift Package Manager), `capacitor.config.json`.
- `server/Dockerfile` - облачный образ OpenCode (bash, git, curl; пользователь 1000; порт из `PORT`).
- `render.yaml` - Blueprint для Render (бесплатный Docker-сервис).
- `server/docker-compose.yml`, `server/fly.toml` - альтернативы для VPS/Fly.io.
- `.github/workflows/ios.yml` - сборка неподписанного `.ipa` на macOS-раннере GitHub Actions.
- `tools/serve.mjs` - статический сервер для локальной разработки.

## Свой сервер: варианты

### Render (без компьютера)

Ссылка «Deploy to Render» выше создаёт сервис из `render.yaml`. При создании Render попросит только `OPENCODE_PASSWORD` - придумайте пароль и запомните его. Бесплатные модели OpenCode доступны сразу, а ключи своих провайдеров можно добавить позже в приложении (Модель → «Подключить модель») или переменными окружения Render (`GEMINI_API_KEY`, `OPENROUTER_API_KEY`, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`).

`server/Dockerfile` передаёт `--cors https://slacker020.github.io` (origin PWA) и origin'ы Capacitor (`capacitor://localhost`, `https://localhost`), поэтому приложение с GitHub Pages и iOS-сборка работают с облачным сервером без дополнительной настройки. Если вы разместите PWA на другом домене, добавьте свой `--cors <origin>` в команду запуска.

### Docker / VPS / Fly.io

```bash
cd server
# .env: OPENCODE_PASSWORD=длинный-секрет, при желании OPENROUTER_API_KEY=...
docker compose up -d
```

Сервер будет доступен на `http://<host>:4096`. Для интернета поставьте перед ним HTTPS-прокси (Caddy, Nginx, Traefik) или используйте `fly.toml` (`fly launch --copy-config`, затем `fly secrets set OPENCODE_PASSWORD=...`). В приложении укажите внешний HTTPS-адрес и пароль.

`opencode serve` по умолчанию принимает Basic auth: логин `opencode`, пароль из `OPENCODE_PASSWORD`. Все запросы к API идут с этим заголовком; CORS OpenCode разрешает для сторонних origin, поэтому PWA с GitHub Pages работает с сервером на другом домене.

## iOS-приложение (.ipa)

На Windows Xcode недоступен, поэтому сборка идёт в GitHub Actions на macOS:

1. Репозиторий → Actions → «iOS build (unsigned .ipa)» → Run workflow.
2. После сборки скачайте артефакт `OpenCodeMobile-unsigned-ipa` (zip с `OpenCodeMobile-unsigned.ipa`).
3. Установка неподписанного IPA на iPhone: Sideloadly, AltStore, SideStore или TrollStore - с вашим Apple ID (бесплатный аккаунт подписывает на 7 дней, платный - на год). Приложение полностью автономно: внутри тот же PWA, сервер указывается при первом запуске.
4. Для сборки подписанного IPA добавьте в workflow шаг импорта сертификата и provisioning profile (секреты GitHub) и уберите `CODE_SIGNING_ALLOWED=NO`.

Bundle ID: `io.github.slacker020.opencodecloud`, минимальная iOS 16. В `Info.plist` разрешён HTTP для самостоятельно размещённых серверов; облачный Render работает по HTTPS.

## Безопасность

- Пароль сервера и ссылка сопряжения хранятся только в `localStorage` устройства.
- API-ключи провайдеров отправляются на ваш сервер OpenCode и хранятся в его credential store, а не в приложении и не в репозитории.
- Не публикуйте пароль сервера: любой, у кого есть адрес и пароль, получает доступ к агенту и файлам в контейнере.
- `render.yaml` не содержит секретов: пароль задаётся при создании сервиса.
