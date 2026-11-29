require_relative "../lib/engine"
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

config = Configurator.load
config["database"]["path"] = "data/engine_test.sqlite3"
config["run"]["archive_name"] = "engine_test.zip"
test_db = File.expand_path("../data/engine_test.sqlite3", __dir__)
File.delete(test_db) if File.exist?(test_db)

puts "Errors must not crash the Engine"
engine = Engine.new(config: config)
engine.load_config
engine.run_methods(["does_not_exist"])
check("unknown method is reported") { engine.summary[:errors].size == 1 }
engine.run_methods(["run_save_to_json"])
check("saving before parsing is skipped, not crashed") { engine.summary[:errors].size == 2 }

puts "\nFull run (takes about a minute)"
summary = Engine.new(config: config).run
check("items were collected") { summary[:fetched].to_i > 0 }
check("items were saved as new rows") { summary[:sqlite][:inserted] == summary[:fetched] - summary[:rejected] }
check("no errors") { summary[:errors].empty? }
check("archive file exists") { summary[:archive] && File.exist?(summary[:archive]) }

puts "\nSecond run mustn't create duplicates"
summary2 = Engine.new(config: config).run
check("second run inserts 0 new rows") { summary2[:sqlite][:inserted] == 0 }

puts "\n#{$passed} passed, #{$failed} failed"