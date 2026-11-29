# Web Data Collector

Лабораторна робота: збір даних із вебресурсу з використанням багатопотоковості та збереженням у базу даних.

## Призначення

Програма збирає інформацію про книги з навчального сайту [books.toscrape.com](https://books.toscrape.com) (категорія Mystery) і зберігає її:

- у базу даних SQLite (за потреби також у MongoDB)
- у файли JSON, CSV і YAML
- обкладинки книжок завантажуються в папку `media/`, у підпапки за категоріями
- результати пакуються в ZIP-архів

Сторінки книжок обробляються кількома потоками. Усі етапи роботи записуються в лог.

Сайт books.toscrape.com створений для парсингу, тому збирати з нього дані дозволено. Між запитами діє пауза (`delay`), щоб не перевантажувати сайт.

## Вимоги до середовища

- Ruby 3.4 або новіше (перевірено на Ruby 4.0) і Bundler
- Windows: Ruby з DevKit (RubyInstaller)
- доступ до інтернету
- MongoDB потрібна лише якщо вмикається збереження в MongoDB (наприклад, через Docker)

## Встановлення залежностей

```
bundle install
```

## Налаштування

Усі параметри знаходяться в `config/settings.yml`.

| Параметр | Призначення |
|---|---|
| `source.url` | адреса першої сторінки каталогу |
| `source.max_pages` | скільки сторінок каталогу обробити |
| `source.delay` | мінімальна пауза між запитами (секунди), спільна для всіх потоків |
| `source.timeout` | скільки секунд чекати відповідь сайту |
| `source.user_agent` | назва, якою програма представляється сайту |
| `threads` | кількість потоків |
| `media_dir` | папка для зображень |
| `selectors` | CSS-селектори для пошуку даних на сторінках |
| `application.name` | назва програми (виводиться в лог) |
| `application.log_level` | рівень логування (`info`, `error`) |
| `database.adapter` | тип бази даних: `sqlite` або `mongodb` |
| `database.path` | шлях до файлу SQLite |
| `database.mongodb` | адреса (`uri`) та назва бази MongoDB |
| `output.dir` | папка для результатів |
| `run.methods` | які кроки виконувати і в якому порядку |
| `run.archive`, `run.archive_name` | чи створювати ZIP-архів і яка в нього назва |

Доступні кроки для `run.methods`: `run_website_parser`, `run_save_to_sqlite`, `run_save_to_json`, `run_save_to_csv`, `run_save_to_yaml`, `run_save_to_mongodb`. Щоб пропустити крок, достатньо прибрати його зі списку.

Приватні значення (наприклад, паролі) слід зберігати в `config/settings.local.yml`. Цей файл перекриває `settings.yml` і не потрапляє в Git.

### Селектори

| Поле | CSS-селектор | Що береться | Обробка |
|---|---|---|---|
| посилання на книгу | `article.product_pod h3 a` | атрибут `href` | перетворюється на повну адресу |
| наступна сторінка | `li.next a` | атрибут `href` | використовується для переходу по каталогу |
| name | `div.product_main h1` | текст | |
| price | `div.product_main p.price_color` | текст | прибирається «£», число |
| description | `#product_description + p` | текст | необов'язкове поле |
| image | `#product_gallery img` | атрибут `src` | зображення зберігається в `media/<категорія>/` |
| category | `ul.breadcrumb li:nth-child(3) a` | текст | |
| rating | `div.product_main p.star-rating` | клас (One…Five) | слово перетворюється на число 1–5 |
| availability | `div.product_main p.availability` | текст | необов'язкове поле |

Якщо структура сайту зміниться, програма запише в лог, що селектор нічого не знайшов (або що посилань на книги немає), і завершиться без аварії. Для виправлення достатньо змінити селектор у `config/settings.yml`.

## Запуск

```
bundle exec ruby main.rb
```

або через Rake:

```
bundle exec rake run
```

## Тести

```
bundle exec ruby test/test_item.rb
bundle exec ruby test/test_collection.rb
bundle exec ruby test/test_parser.rb
bundle exec ruby test/test_database.rb
bundle exec ruby test/test_config.rb
bundle exec ruby test/test_engine.rb
```

Усі тести разом:

```
bundle exec rake test
```

`test_parser.rb` і `test_engine.rb` завантажують сторінки з сайту, тому працюють довше (кілька хвилин). Тести MongoDB в `test_database.rb` пропускаються, якщо MongoDB не запущена.

## Приклад результату

Підсумок у терміналі:

```
SUMMARY
Status:         ok
Fetched:        20 (rejected: 0)
Saved to SQLite: 20 new, 0 updated
Saved to Mongo:  not run
Files created:  3
Archive:        output/results.zip
Duration:       42.4 s
```

Під час повторного запуску записи в SQLite не дублюються: `0 new, 20 updated`.

Приклад запису в `output/books.json`:

```json
{
  "name": "Sharp Objects",
  "price": 47.82,
  "category": "Mystery",
  "image_path": "media/mystery/sharp_objects.jpg",
  "url": "https://books.toscrape.com/catalogue/sharp-objects_997/index.html",
  "rating": 4,
  "availability": "In stock (20 available)"
}
```

## Структура проєкту

| Папка або файл | Призначення |
|---|---|
| `main.rb` | точка входу |
| `Rakefile` | завдання `run` і `test` |
| `Gemfile` | залежності |
| `config/` | `settings.yml` |
| `lib/item.rb` | клас `Item` (одна книга) |
| `lib/item_container.rb` | модуль `ItemContainer` (додавання, видалення, `method_missing`) |
| `lib/item_collection.rb` | клас `ItemCollection` (колекція, `Enumerable`, збереження у файли) |
| `lib/simple_website_parser.rb` | парсер сайту (Mechanize, Nokogiri, потоки) |
| `lib/database_connector.rb` | підключення до SQLite і MongoDB, збереження без дублікатів |
| `lib/configurator.rb` | завантаження та перевірка конфігурації |
| `lib/engine.rb` | головний процес, який з'єднує всі частини |
| `lib/archiver.rb` | створення ZIP-архіву |
| `lib/logger_manager.rb` | логування |
| `test/` | тести |
| `data/`, `media/`, `output/`, `logs/` | база даних, зображення, результати, лог (створюються автоматично) |

## Логи

Усі етапи записуються у `logs/app.log`: початок і завершення роботи, адреса джерела, кількість отриманих і збережених записів. Помилки мають мітки `[NETWORK]`, `[PARSING]` і `[DATABASE]`. Користувач бачить короткі повідомлення в терміналі, а технічні подробиці зберігаються в лозі.

## Git

Код зберігається в Git. У `.gitignore` додано: `logs/`, `data/*.sqlite3`, `output/`, `media/`, `config/settings.local.yml`.

Репозиторій: `<посилання на репозиторій>`