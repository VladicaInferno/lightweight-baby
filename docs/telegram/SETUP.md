# Telegram-группа тестеров + бот релизов

Бот пишет в группу:
- **релиз**: когда на GitHub публикуется Release (вручную или из iOS-workflow) —
  заметки к версии + ссылки на APK / .ipa. Если у релиза нет своего текста,
  берётся раздел этой версии из [`CHANGELOG.md`](../../CHANGELOG.md);
- **апдейт**: любой текст по кнопке Actions → *Telegram testers group* → *Run workflow*,
  mode = `message`.

Код: [`tools/telegram_notify.py`](../../tools/telegram_notify.py),
[`.github/workflows/telegram.yml`](../../.github/workflows/telegram.yml).

## 1. Группа и бот (в Telegram)

1. Бот уже создан в @BotFather, токен у тебя.
2. Telegram → *Новая группа* → название, например `Lightweight Baby · Testers`.
   Добавь в неё бота по его @username.
3. Группа → *Изменить* → *Администраторы* → добавь бота (нужно, чтобы он мог
   закреплять сообщения о релизах; писать он может и без этого).
4. Друзей зови по ссылке: группа → *Изменить* → *Пригласительные ссылки*.
5. В группе отправь `/start@<username_бота>` — так бот «увидит» группу.

## 2. ID группы

Открой в браузере (подставь токен):

```
https://api.telegram.org/bot<ТОКЕН>/getUpdates
```

Найди `"chat":{"id":-100…,"title":"Lightweight Baby · Testers"` — это число
с минусом и есть ID. Если ответ пустой `[]`, ещё раз напиши в группе
`/start@<username_бота>` и обнови страницу.

(Когда workflow будет на ветке `main`, то же самое делает
Actions → *Telegram testers group* → *Run workflow* → mode `find-chat-id`.)

## 3. GitHub

Репозиторий → *Settings* → *Secrets and variables* → *Actions*:

| Где | Имя | Значение |
|---|---|---|
| Secrets → New repository secret | `TELEGRAM_BOT_TOKEN` | токен от @BotFather |
| Variables → New repository variable | `TELEGRAM_CHAT_ID` | ID группы, например `-1001234567890` |
| Variables (необязательно) | `TELEGRAM_PIN` | `true` — закреплять сообщения о релизах |
| Variables (необязательно) | `TELEGRAM_THREAD_ID` | ID темы, если в группе включены темы |

Токен только в *Secrets*: репозиторий публичный, в код и в переменные его не класть.

## 4. Как выпускать релиз

1. Добавь раздел `## 1.6.0` наверх `CHANGELOG.md` (или напиши текст прямо в Release).
2. GitHub → *Releases* → *Draft a new release* → тег `v1.6.0`, приложи APK →
   *Publish release*.
3. Бот сразу пишет в группу; iOS-workflow затем докладывает .ipa в тот же релиз
   (ссылка «Release page» в сообщении ведёт туда).

Повторить сообщение о релизе: *Run workflow* → mode `release`, tag `v1.6.0`.

## Если что-то не так

Смотри лог запуска в Actions:
- `TELEGRAM_BOT_TOKEN secret is not set` — нет секрета;
- `chat not found` — неверный `TELEGRAM_CHAT_ID` или бота нет в группе;
- `The group became a supergroup` — Telegram сменил ID группы, в логе новое число,
  обнови переменную.
