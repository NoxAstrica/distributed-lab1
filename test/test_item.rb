require_relative "../lib/item"

include MyApplicationMelnychuk

item = Item.new(name: "Dune", price: 150) do |i|
  i.category = "Sci-Fi"
end
puts item.info
item.update { |i| i.price = 100 }
p item
puts Item.generate_fake.info
puts Item.new(price: 10) < Item.new(price: 20)