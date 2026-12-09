# AutoCatalog — ПР6

Flutter Web: каталог автомобилей, REST API и три роли. Проект после ПР6; переход к итоговому проекту ещё не выполнен.

## Локальный запуск

Windows: `start.bat`. Приложение: http://localhost:5555, API: http://localhost:8080/api.

Учебные аккаунты:

| Роль | Почта | Пароль |
|---|---|---|
| Клиент | client@example.test | Client123! |
| Менеджер | manager@example.test | Manager123! |
| Администратор | admin@example.test | Admin123! |

Это демонстрационные аккаунты тестового API. Локальные базы пользователей и активные сессии в репозиторий не включены.

## Качество

`flutter analyze`, `flutter test`, `dart format --set-exit-if-changed lib test`, `node --test api/server.test.js tool/serve_web.test.cjs`.

Flutter: ревизия `155e144f0f`, Dart 3.10 beta. CI использует ту же ревизию.

## Публикация

GitHub Pages настраивается через `.github/workflows/pages.yml`. Переменные репозитория: `API_BASE_URL` (доступный HTTPS REST API с `/api`) и `PAGES_BASE_HREF` (фактический путь Pages с обеими косыми чертами).

Backend: `node mock-server.js`; на хостинге задать `HOST=0.0.0.0`, `PORT` и `CORS_ORIGIN=https://strelochick.github.io`. Для постоянного сохранения данных нужен постоянный каталог `api/data`.

На момент подготовки этого файла HTTPS API и работающий сайт Pages ещё не опубликованы. Не считайте наличие репозитория готовой публикацией приложения.
