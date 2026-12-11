# Установка Lightweight Baby на iPhone (AltStore)

Приложения нет в App Store. Ты ставишь его сам через **AltStore** со своим бесплатным Apple ID. В первый раз это занимает минут 15, и один раз нужен компьютер.

**Источник для обновлений:** `https://github.com/VladicaInferno/lightweight-baby/releases/latest/download/altstore-source.json`
**Файл .ipa:** [последний релиз](https://github.com/VladicaInferno/lightweight-baby/releases/latest)

## 1. Поставить AltStore (один раз, нужен компьютер)
1. На Windows или Mac скачай **AltServer** с [altstore.io](https://altstore.io) и установи. На Windows ещё нужны iTunes и iCloud с сайта apple.com (не из Microsoft Store).
2. Подключи iPhone кабелем, разблокируй и нажми **Доверять**.
3. Нажми на значок AltServer (трей в Windows / строка меню на Mac) → **Install AltStore** → выбери iPhone → войди со своим Apple ID. Можно запасной Apple ID.
4. На iPhone: **Настройки → Основные → VPN и управление устройством** → твой Apple ID → **Доверять**.
5. iOS 16 и новее: **Настройки → Конфиденциальность и безопасность → Режим разработчика** → включить, перезагрузить, подтвердить.

## 2. Поставить Lightweight Baby
Любой из вариантов:
- **С обновлениями (лучше):** AltStore → **Sources** → **+** → вставь адрес источника выше → открой Lightweight Baby → **Free** / **Install**.
- **Из файла:** скачай `.ipa` из релиза в Safari → AltStore → **My Apps** → **+** → выбери файл.

## 3. Чтобы не слетало (каждые 7 дней)
Бесплатный Apple ID подписывает приложения только на 7 дней. AltStore продлевает их сам, когда iPhone и компьютер с AltServer в одной Wi-Fi сети (AltServer должен быть запущен). Можно и вручную: AltStore → **My Apps** → **Refresh All**. Если приложение истекло, данные не пропадают: продли, и оно снова откроется.

## Полезно знать
- С бесплатным Apple ID одновременно можно держать 3 таких приложения (AltStore считается за одно).
- **Apple Health** в таких сборках может не работать. Тогда вводи длительность и калории тренировки вручную на экране завершения.
- **Бэкап в Google Drive** работает, только если в сборке настроен Google-клиент. Иначе: Настройки → Data → Export to file (CSV), файл можно сохранить в «Файлы» / iCloud Drive.
- **Фото еды** работают с твоим собственным ключом Claude API (Settings → Food). Ключ хранится только на телефоне.
- Нет компьютера для продления? **SideStore** ([sidestore.io](https://sidestore.io)) продлевает прямо на телефоне, но настраивать его сложнее.
