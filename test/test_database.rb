require_relative "../lib/database_connector"
include MyApplicationMelnychuk

$passed = 0
$failed = 0

def check(description)
  if yield
    $passed += 1
    puts "PASS: #{description}"
  else
    $failed += 1
    puts "FAIL: #{description}"
  end
rescue StandardError => e
  $failed += 1
  puts "FAIL: #{description} (#{e.class}: #{e.message})"
end

def raises?(error_class)
  yield
  false
rescue error_class
  true
end

def sample_collection
  collection = ItemCollection.new
  collection.add_item(Item.new(name: "Dune", price: 420, category: "Sci-Fi", url: "https://example.com/dune"))
  collection.add_item(Item.new(name: "Emma", price: 300, category: "Classic", url: "https://example.com/emma"))
  collection
end

def run_checks(label, config)
  puts "\n#{label}"
  connector = DatabaseConnector.new(config)
  check("#{label}: not connected before connect") { !connector.connected? }
  connector.connect_to_database
  check("#{label}: connected") { connector.connected? }

  connector.save_collection(sample_collection)
  first_count = connector.count_items
  connector.save_collection(sample_collection) #twice on purpose
  check("#{label}: no duplicates after saving twice") { connector.count_items == first_count }

  changed = Item.new(name: "Dune", price: 999, category: "Sci-Fi", url: "https://example.com/dune")
  connector.save_item(changed)
  check("#{label}: same url updates, not duplicates") { connector.count_items == first_count }
  check("#{label}: find_by_url sees the new price") { connector.find_by_url("https://example.com/dune").price == 999 }
  check("#{label}: find_by_url returns nil for unknown url") { connector.find_by_url("https://nope").nil? }
  check("#{label}: load_items returns an ItemCollection") { connector.load_items.is_a?(ItemCollection) }
  check("#{label}: item without url is rejected") { raises?(ArgumentError) { connector.save_item(Item.new(name: "No url")) } }
  check("#{label}: non-Item is rejected") { raises?(ArgumentError) { connector.save_item("text") } }

  check("#{label}: closes") { connector.close_connection }
  check("#{label}: not connected after close") { !connector.connected? }
  check("#{label}: saving after close raises DatabaseError") { raises?(DatabaseError) { connector.count_items } }
end

sqlite_config = { "database" => { "adapter" => "sqlite", "path" => "data/test.sqlite3" } }
test_db = File.expand_path("../data/test.sqlite3", __dir__)
File.delete(test_db) if File.exist?(test_db)
run_checks("SQLite", sqlite_config)

check("unsupported type raises UnsupportedDatabaseError") do
  raises?(UnsupportedDatabaseError) do
    DatabaseConnector.new({ "database" => { "adapter" => "oracle" } }).connect_to_database
  end
end

mongo_config = { "database" => { "adapter" => "mongodb",
                                 "mongodb" => { "uri" => "mongodb://localhost:27017",
                                                "database" => "books_scraper_test" } } }
begin
  run_checks("MongoDB", mongo_config)
rescue DatabaseError => e
  puts "\nMongoDB skipped: #{e.message}"
  puts "(Start it with: docker compose up -d mongo, from your Kafka lab folder)"
end

puts "\n#{$passed} passed, #{$failed} failed"