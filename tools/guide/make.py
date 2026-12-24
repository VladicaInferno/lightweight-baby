"""Builds the Lightweight Baby user guide (EN + UK) as HTML, then PDF via Playwright."""
import html, sys

T = {
 'en': dict(
  lang='en', title='User guide', ver='Version 1.5 · Android · iPhone',
  tag='Strength log for plans, working weights, body weight and food. Everything stays on your phone.',
  toc='Contents',
  sections=[
   ('Install', None, [
     '<b>Android</b>: get <b>LightweightBaby-v1.5.0.apk</b> from the testers\' Telegram group or the GitHub release page. Open the APK on the phone. If Android asks, allow <b>Install unknown apps</b> for the app you opened it from (Files, Telegram, Chrome).',
     '<b>iPhone</b>: install <b>AltStore</b> or <b>SideStore</b> with your free Apple ID, then add the .ipa from the release (step-by-step guide linked in the group). The app must be refreshed every 7 days; AltStore does it by itself over Wi-Fi. Apple Health may be unavailable in such builds.',
     'New versions install over the old one and keep all your data.',
     'Requirements: Android 8+ or iOS 15+. No account and no internet needed, except for the optional Drive backup and meal photo estimates.',
   ], []),
   ('First start', 'A short welcome guides you through the basics. You can replay it any time in Settings → Help → Show welcome again.', [
     '<b>Language</b>: English or Ukrainian. Change it later in Settings → Language.',
     '<b>How it works</b>: plan days A, B, C rotate in order; you log one working set per exercise; next time you see your previous result.',
     '<b>How do you start</b>: the <b>sample plan</b> (Full body A/B/C, empty weights), <b>build my own</b> (empty plan, then pick exercises), or <b>restore a backup</b> (CSV from another phone).',
     '<b>Optional extras</b>: log today\'s weight, set the weigh-in reminder, fill in the food profile. Everything else can wait.',
   ], ['01_welcome', '02_how', '03_start', '04_extras']),
   ('Train tab and plans', None, [
     'The Train tab shows the <b>next day</b> of your active plan and its exercises with your last result. Tap <b>START WORKOUT</b>.',
     'Days go in order A → B → C → A, whatever weekday it is. Tap another day chip to train it instead.',
     'Red <b>TIP</b> cards explain each screen the first time. Tap <b>Got it</b> to hide them; Settings → Help → Show tips again brings them back.',
     'The list icon (top right) opens <b>Plans</b>. The plan marked ACTIVE is used for training. Tap a plan to rename days, add exercises from the library (89 exercises with photos), set starting weight, reps and sets, and drag to reorder.',
     'Tap any exercise for its photos, muscles, your records and its progress chart.',
   ], ['05_home_tip', '07_plans', '08_plan_edit', '09_exercise']),
   ('Workout mode', 'Full-screen, one exercise per page. The screen stays on.', [
     '<b>LAST TIME</b> shows your previous result for the exercise.',
     'Warm-up cards suggest two lighter sets. They are only a hint; you log the <b>working set</b>.',
     'Set the weight with <b>−2.5 / −2 / +2 / +2.5</b> (tap the number to type it) and the reps with the arrows. If last time you hit 12+ reps, the “Last time” block turns red (<b>LIGHTWEIGHT!</b>) with +2 / +2.5 / +5 kg buttons. Timed exercises (plank) have a timer and a stopwatch.',
     'Tap <b>DONE · NEXT</b>. Swipe to jump between exercises; the list icon shows them all. <b>Skip</b> leaves an exercise out.',
     'At the end enter the <b>duration and calories</b> from your watch, or tap <b>Get from Health Connect</b> if the watch syncs there. If you leave mid-workout, a <b>Resume</b> card waits on the Train tab.',
   ], ['10_workout_tip', '11_workout', '12_workout_plank', '13_finish']),
   ('Progress', None, [
     '<b>Exercises</b>: best working weight per exercise and the change since the start.',
     '<b>Workouts</b>: totals (sessions, last 30 days, hours, calories) and every session with duration and calories. Tap one to see or edit it.',
   ], ['14_progress', '15_workouts']),
   ('Food', 'Optional. Needs your own Anthropic API key (see Settings).', [
     'Tap <b>PHOTO</b> (camera), the gallery icon, or the text icon (e.g. "buckwheat 200 g, 2 eggs"). Add a note if you like and tap <b>Estimate</b>: nothing is sent (and paid) before that. Claude returns the dish, ingredients with grams, kcal and protein/fat/carbs.',
     'Correct anything before saving: name, numbers, meal type, time, portion ×½ to ×2. Add a note for Claude and tap <b>Re-estimate</b>.',
     'The top card shows eaten vs. target, macros and the day\'s <b>balance</b> (eaten minus burned). Burned = basal metabolism + active calories from the watch, or an estimate from your profile.',
     'Profile icon (top right): sex, birth year, height, activity and goal (cut, maintain, bulk and rate per week). They set the calorie target and protein (2 g per kg).',
     'Cost: about $0.001 per photo with Haiku, about $0.01 with Sonnet (Settings → Food AI → model).',
   ], ['16_food', '17_meal', '18_profile']),
   ('Body weight', None, [
     'Tap <b>Log weight</b> once a day, ideally in the morning in the same conditions.',
     'The chart shows daily values and the <b>7-day average</b>, which is the number to watch. Periods: 1M, 3M, 6M, 1Y, all.',
     'The daily reminder (Settings → Weigh-in reminder) opens straight into the log dialog.',
   ], ['19_body']),
   ('Settings', None, [
     '<b>Language</b> (switches every screen at once), <b>Plans</b>, <b>Exercise library</b> (add your own exercises), warm-up hints, keep screen on.',
     '<b>Weigh-in reminder</b>: on/off and time.',
     '<b>Food AI</b>: paste your key (console.anthropic.com → API keys) and choose the model. The key stays on the phone and is never backed up.',
     '<b>Smartwatch</b>: turn on Health Connect to read workouts, calories, heart rate, steps and basal metabolism from your watch app (e.g. Mi Fitness, Samsung Health, Fitbit). Sleep, steps, body and food data are also read and saved to the Drive backup. On iPhone the same comes from Apple Health.',
     '<b>Google Drive backup</b>: sign in with your Google account; the app keeps CSV tables and meal photos in a "Lightweight Baby" folder in your own Drive and backs up automatically.',
     '<b>Data</b>: export to a CSV file, share a backup, or import a CSV (merged with what is on the phone). Use it to move to a new phone.',
     '<b>Help</b>: show the welcome again, show tips again.',
   ], ['20_settings', '21_settings_more', '22_settings_end']),
   ('Privacy and FAQ', None, [
     '<b>Where is my data?</b> Only on your phone, plus your own Google Drive if you connect it. There is no server and the developer receives nothing.',
     '<b>What is sent to Anthropic?</b> Only the meal photo or text you ask to estimate, with your key. Nothing else.',
     '<b>Why can\'t I connect Google Drive?</b> While the app is in testing, your Gmail must be added as a tester by the developer. Ask for it.',
     '<b>Uninstalling</b> deletes everything on the phone. Export a CSV first if you want to keep it.',
     'Privacy policy: vladicainferno.github.io/lightweight-baby/privacy.html',
   ], []),
  ]),
 'uk': dict(
  lang='uk', title='Інструкція', ver='Версія 1.5 · Android · iPhone',
  tag='Силовий щоденник: плани, робочі ваги, вага тіла й харчування. Усе зберігається на телефоні.',
  toc='Зміст',
  sections=[
   ('Встановлення', None, [
     '<b>Android</b>: візьми <b>LightweightBaby-v1.5.0.apk</b> у Telegram-групі тестерів або на сторінці релізу GitHub. Відкрий APK на телефоні. Якщо Android запитає, дозволь <b>Встановлення невідомих застосунків</b> для програми, з якої відкриваєш файл (Файли, Telegram, Chrome).',
     '<b>iPhone</b>: встанови <b>AltStore</b> або <b>SideStore</b> зі своїм безкоштовним Apple ID і додай .ipa з релізу (покрокова інструкція є в групі). Застосунок треба оновлювати кожні 7 днів, AltStore робить це сам через Wi-Fi. Apple Health у таких збірках може бути недоступний.',
     'Нові версії ставляться поверх старої, усі дані зберігаються.',
     'Потрібно: Android 8+ або iOS 15+. Акаунт та інтернет не потрібні, крім необов’язкового бекапу на Google Диск і оцінки їжі за фото.',
   ], []),
   ('Перший запуск', 'Короткий вступ пояснює основне. Його можна переглянути знову: Опції → Довідка → Показати вступ знову.', [
     '<b>Мова</b>: англійська або українська. Змінити можна в Опції → Мова.',
     '<b>Як це працює</b>: дні плану A, B, C йдуть по черзі; у кожній вправі записуєш один робочий підхід; наступного разу бачиш попередній результат.',
     '<b>З чого почнемо</b>: <b>готовий план</b> (Full body A/B/C, ваги порожні), <b>скласти свій</b> (порожній план, далі обираєш вправи) або <b>відновити бекап</b> (CSV з іншого телефона).',
     '<b>Додатково</b>: запиши сьогоднішню вагу, увімкни нагадування про зважування, заповни профіль харчування. Решта почекає.',
   ], ['01_welcome', '02_how', '03_start', '04_extras']),
   ('Вкладка Тренування і плани', None, [
     'Вкладка Тренування показує <b>наступний день</b> активного плану і його вправи з останнім результатом. Тисни <b>ПОЧАТИ ТРЕНУВАННЯ</b>.',
     'Дні йдуть по черзі A → B → C → A, незалежно від дня тижня. Торкнись іншого дня, щоб тренувати його.',
     'Червоні картки <b>ПОРАДА</b> пояснюють кожен екран при першому відкритті. <b>Зрозуміло</b> ховає їх; Опції → Довідка → Показати поради знову повертає.',
     'Іконка списку (вгорі праворуч) відкриває <b>Плани</b>. План з позначкою АКТИВНИЙ використовується для тренувань. Торкнись плану, щоб перейменувати дні, додати вправи з бібліотеки (89 вправ із фото), задати стартову вагу, повтори й підходи, змінити порядок перетягуванням.',
     'Торкнись будь-якої вправи, щоб побачити фото, м’язи, рекорди та графік прогресу.',
   ], ['05_home_tip', '07_plans', '08_plan_edit', '09_exercise']),
   ('Режим тренування', 'На весь екран, одна вправа на сторінку. Екран не гасне.', [
     '<b>МИНУЛОГО РАЗУ</b> показує твій попередній результат у вправі.',
     'Розминкові картки підказують два легші підходи. Це лише підказка, записуєш <b>робочий підхід</b>.',
     'Вагу змінюй кнопками <b>−2.5 / −2 / +2 / +2.5</b> (торкнись числа, щоб ввести), повтори стрілками. Якщо минулого разу було 12+ повторів, блок «Минулого разу» стане червоним (<b>LIGHTWEIGHT!</b>) з кнопками +2 / +2.5 / +5 кг. Для вправ на час (планка) є таймер і секундомір.',
     'Тисни <b>ДАЛІ</b>. Гортай, щоб перейти між вправами; іконка списку показує всі. <b>Пропустити</b> прибирає вправу з цього тренування.',
     'Наприкінці введи <b>тривалість і калорії</b> з годинника або натисни <b>Взяти з Health Connect</b>, якщо годинник туди синхронізується. Якщо вийти посеред тренування, на вкладці Тренування чекає картка <b>продовжити</b>.',
   ], ['10_workout_tip', '11_workout', '12_workout_plank', '13_finish']),
   ('Прогрес', None, [
     '<b>Вправи</b>: найкраща робоча вага в кожній вправі та зміна від початку.',
     '<b>Тренування</b>: підсумки (сесії, останні 30 днів, години, калорії) і кожна сесія з тривалістю та калоріями. Торкнись, щоб переглянути чи виправити.',
   ], ['14_progress', '15_workouts']),
   ('Харчування', 'Необов’язково. Потрібен власний ключ Anthropic API (див. Опції).', [
     'Тисни <b>ФОТО</b> (камера), іконку галереї або текстову іконку (наприклад «гречка 200 г, 2 яйця»). За бажанням додай примітку й натисни <b>Оцінити</b>: до цього нічого не надсилається (і не оплачується). Claude повертає страву, інгредієнти з грамами, ккал і білки/жири/вуглеводи.',
     'Перед збереженням можна виправити все: назву, цифри, прийом їжі, час, порцію ×½…×2. Додай уточнення для Claude і натисни <b>Оцінити знову</b>.',
     'Верхня картка показує з’їдене проти норми, БЖВ і <b>баланс</b> дня (з’їдене мінус витрачене). Витрачене = базовий обмін + активні калорії з годинника або оцінка за профілем.',
     'Іконка профілю (вгорі праворуч): стать, рік народження, зріст, активність і ціль (сушка, підтримка, маса й темп на тиждень). З них рахується норма калорій і білок (2 г на кг).',
     'Вартість: близько $0.001 за фото з Haiku, близько $0.01 із Sonnet (Опції → Food AI → модель).',
   ], ['16_food', '17_meal', '18_profile']),
   ('Вага тіла', None, [
     'Тисни <b>Записати вагу</b> раз на день, краще зранку в однакових умовах.',
     'Графік показує щоденні значення і <b>середнє за 7 днів</b>, саме на нього варто дивитись. Періоди: 1М, 3М, 6М, 1Р, усе.',
     'Щоденне нагадування (Опції → Нагадування про зважування) відкриває одразу вікно запису.',
   ], ['19_body']),
   ('Опції', None, [
     '<b>Мова</b> (перемикає всі екрани одразу), <b>Плани</b>, <b>Бібліотека вправ</b> (можна додати свої), підказки розминки, екран не гасне.',
     '<b>Нагадування про зважування</b>: увімк./вимк. і час.',
     '<b>Food AI</b>: встав ключ (console.anthropic.com → API keys) і обери модель. Ключ лишається на телефоні й ніколи не потрапляє в бекап.',
     '<b>Смарт-годинник</b>: увімкни Health Connect, щоб читати тренування, калорії, пульс, кроки й базовий обмін із застосунку годинника (Mi Fitness, Samsung Health, Fitbit тощо). Сон, кроки, дані тіла й харчування теж читаються і зберігаються в бекап на Диску. На iPhone те саме береться з Apple Health.',
     '<b>Бекап на Google Диск</b>: увійди своїм Google-акаунтом; застосунок зберігає CSV-таблиці й фото їжі в папці «Lightweight Baby» на твоєму Диску і робить бекап автоматично.',
     '<b>Дані</b>: експорт у CSV, поділитися бекапом або імпорт CSV (об’єднується з даними на телефоні). Так можна переїхати на новий телефон.',
     '<b>Довідка</b>: показати вступ знову, показати поради знову.',
   ], ['20_settings', '21_settings_more', '22_settings_end']),
   ('Приватність і питання', None, [
     '<b>Де мої дані?</b> Лише на телефоні, а також на твоєму Google Диску, якщо підключиш. Сервера немає, розробник нічого не отримує.',
     '<b>Що надсилається в Anthropic?</b> Лише фото або текст страви, який ти просиш оцінити, з твоїм ключем. Більше нічого.',
     '<b>Чому не підключається Google Диск?</b> Поки застосунок у тестуванні, розробник має додати твій Gmail до тестувальників. Попроси про це.',
     '<b>Видалення застосунку</b> стирає все на телефоні. Спершу зроби експорт CSV, якщо хочеш зберегти дані.',
     'Політика конфіденційності: vladicainferno.github.io/lightweight-baby/privacy.html',
   ], []),
  ]),
}

CSS = """
@font-face{font-family:Bebas;src:url(BebasNeue-Regular.ttf)}
@font-face{font-family:Osw;src:url(Oswald.ttf)}
@page{size:A4;margin:0}
*{box-sizing:border-box}
body{margin:0;font-family:'DejaVu Sans','Liberation Sans',sans-serif;color:#eee;background:#000;font-size:10.5pt;line-height:1.45}
.page{width:210mm;height:297mm;overflow:hidden;padding:16mm 16mm 14mm;page-break-after:always;position:relative;background:#000}
h1,h2,.disp{font-family:Bebas,Osw,sans-serif;font-weight:500;letter-spacing:1.5px;margin:0}
h2{font-size:30pt;line-height:1;margin-bottom:3mm;display:flex;align-items:center;gap:4mm}
h2 .n{color:#e10600}
.bar{width:4px;height:22pt;background:#e10600;display:inline-block}
.lead{color:#aaa;margin:0 0 3mm}
ul{margin:0 0 5mm;padding-left:5mm}
li{margin:0 0 1.6mm}
li::marker{color:#e10600}
b{color:#fff}
.shots{display:flex;gap:5mm;justify-content:flex-start;flex-wrap:wrap}
.shots img{width:40.5mm;border-radius:4mm;border:1px solid #262626}
.shots.three img{width:55mm}
.shots.one img{width:70mm}
.cover{display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;background:radial-gradient(circle at 50% 35%,#2a0402 0,#000 60%)}
.cover img{width:42mm}
.cover h1{font-size:56pt;line-height:.95;margin-top:8mm}
.cover .red{color:#e10600}
.cover .sub{font-family:Bebas,Osw;font-size:26pt;letter-spacing:4px;color:#aaa;margin-top:8mm}
.cover .tag{max-width:130mm;color:#bbb;margin-top:6mm;font-size:12pt}
.cover .ver{position:absolute;bottom:14mm;color:#666}
.toc{columns:1;margin-top:4mm}
.toc div{font-family:Bebas,Osw;font-size:15pt;letter-spacing:1px;border-bottom:1px solid #222;padding:2mm 0;display:flex;gap:5mm}
.toc span{color:#e10600;width:10mm}
.foot{position:absolute;bottom:8mm;left:16mm;right:16mm;color:#555;font-size:8pt;display:flex;justify-content:space-between}
"""

def build(lang):
    d = T[lang]
    out = [f'<!DOCTYPE html><html lang="{lang}"><head><meta charset="utf-8"><style>{CSS}</style></head><body>']
    out.append(f'''<div class="page cover"><img src="logo_mark.png"><h1>LIGHTWEIGHT<br><span class="red">BABY!</span></h1>
<div class="sub">{d["title"].upper()}</div><div class="tag">{d["tag"]}</div>
<div class="toc" style="width:120mm;text-align:left;margin-top:12mm">''' +
      ''.join(f'<div><span>{i+1:02d}</span>{html.escape(s[0])}</div>' for i, s in enumerate(d['sections'])) +
      f'</div><div class="ver">{d["ver"]}</div></div>')
    # pack sections onto pages: a section with 4 shots gets its own page; small ones share
    secs = [(i,) + tuple(x) for i, x in enumerate(d['sections'])]
    pages = [[secs[0], secs[1]]] + [[x] for x in secs[2:]]
    for pn, pg in enumerate(pages):
        out.append('<div class="page">')
        for i, title, lead, items, shots in pg:
            out.append(f'<h2><span class="bar"></span><span class="n">{i+1:02d}</span> {html.escape(title).upper()}</h2>')
            if lead: out.append(f'<p class="lead">{lead}</p>')
            out.append('<ul>' + ''.join(f'<li>{x}</li>' for x in items) + '</ul>')
            if shots:
                cls = {1: 'one', 2: 'three', 3: 'three'}.get(len(shots), '')
                out.append(f'<div class="shots {cls}">' + ''.join(f'<img src="shots/{lang}/{s}.png">' for s in shots) + '</div>')
            out.append('<div style="height:6mm"></div>')
        out.append(f'<div class="foot"><span>Lightweight Baby · {d["title"]}</span><span>{pn+2}</span></div></div>')
    out.append('</body></html>')
    open(f'guide_{lang}.html', 'w').write('\n'.join(out))

for l in ('en', 'uk'):
    build(l)
