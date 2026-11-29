require "yaml"
require_relative "../lib/simple_website_parser"
require_relative "../lib/configurator"
include MyApplicationMelnychuk

config = MyApplicationMelnychuk::Configurator.load

puts "Real run"
parser = SimpleWebsiteParser.new(config)
collection = parser.start_parse
puts "Collected: #{collection.size} items"
collection.first(3).each do |item|
  puts item.info
end
collection.save_to_json

puts "\nBad URL (must not crash)"
bad_config = config.merge("source" => config["source"].merge("url" => "https://books.toscrape.com/nope.html"))
bad_result = SimpleWebsiteParser.new(bad_config).start_parse
puts "Collected: #{bad_result.size} items (expected 0)"