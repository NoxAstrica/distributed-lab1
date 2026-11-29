require_relative "../lib/item_collection"
require "tmpdir"
include MyApplicationMelnychuk

$passed = 0
$failed = 0

def check(description)
  result = yield
  if result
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

# setup
collection = ItemCollection.new
collection.add_item(Item.new(name: "Dune", price: 420, category: "Sci-Fi", rating: 9))
collection.add_item(Item.new(name: "Hannibal", price: 490, category: "Thriller", rating: 5))
collection.add_item(Item.new(name: "Sad Cypress", price: 310, category: "Mystery", rating: 8))
collection.add_item(Item.new(name: "Cards on the Table", price: 310, category: "Mystery", rating: 0))

check("size is 4") { collection.size == 4 }
check("not empty") { !collection.empty? }
check("class_info mentions the class") { ItemCollection.class_info.include?("ItemCollection") }
check("each works (Enumerable)") { collection.each.to_a.size == 4 }

# enumerable
check("values_of(:name)") { collection.values_of(:name).first == "Dune" }
check("where(:category, 'Mystery') finds 2") { collection.where(:category, "Mystery").size == 2 }
check("where_not(:category, 'Mystery') finds 2") { collection.where_not(:category, "Mystery").size == 2 }
check("find_by(:name, 'hannib')") { collection.find_by(:name, "hannib").name == "Hannibal" }
check("find_by returns nil when nothing matches") { collection.find_by(:name, "zzz").nil? }
check("sum_of(:price) is 1530") { collection.sum_of(:price) == 1530.0 }
check("all_match? price > 0") { collection.all_match? { |item| item.price.to_f > 0 } }
check("any_match? rating zero") { collection.any_match? { |item| item.rating.to_i.zero? } }
check("none_match? free books") { collection.none_match? { |item| item.price.to_f.zero? } }
check("count_where(:category, 'Mystery') is 2") { collection.count_where(:category, "Mystery") == 2 }
check("sorted_by_price starts with a 310 book") { collection.sorted_by_price.first.price == 310 }
check("sorted_by_price ends with Hannibal") { collection.sorted_by_price.last.name == "Hannibal" }
check("sorted_by(:name) starts with Cards") { collection.sorted_by(:name).first.name == "Cards on the Table" }
check("unique_values_of(:category) has 3") { collection.unique_values_of(:category).size == 3 }

# guards
check("sum_of(:name) raises ArgumentError") { raises?(ArgumentError) { collection.sum_of(:name) } }
check("find_by(:price, ...) raises ArgumentError") { raises?(ArgumentError) { collection.find_by(:price, "42") } }
check("where(:categroy, ...) typo raises ArgumentError") { raises?(ArgumentError) { collection.where(:categroy, "x") } }
check("add_item rejects a string") { raises?(ArgumentError) { collection.add_item("not an item") } }

generated = ItemCollection.new
generated.generate_test_items(3)
check("generate_test_items adds 3") { generated.size == 3 }

removed = collection.remove_item(collection.first)
check("remove_item returns the item") { removed.name == "Dune" }
check("size is 3 after remove") { collection.size == 3 }

check("save_to_file") { File.exist?(collection.save_to_file) }
check("save_to_json") { File.exist?(collection.save_to_json) }
check("save_to_csv") { File.exist?(collection.save_to_csv) }
check("save_to_yml creates one file per item") do
  Dir.mktmpdir do |dir|
    Dir.glob(File.join(collection.save_to_yml(dir), "*.yml")).size == 3
  end
end

collection.delete_items
check("empty after delete_items") { collection.empty? }
check("saving an empty collection returns nil") { collection.save_to_json.nil? }
check("show_all_items works on empty collection (method_missing)") do
  collection.show_all_items
  true
end
check("unknown method still raises NoMethodError") { raises?(NoMethodError) { collection.something_else } }

puts "\n#{$passed} passed, #{$failed} failed"