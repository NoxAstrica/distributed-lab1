require "faker"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class Item
    include Comparable

    DEFAULTS = {
      name: "unknown",
      price: 0.0,
      description: "",
      category: "uncategorized",
      image_path: "",
      url: "",
      rating: 0,
      availability: ""
    }.freeze

    NUMERIC_ATTRIBUTES = %i[price rating].freeze
    TEXT_ATTRIBUTES = %i[name description category image_path url availability].freeze

    attr_accessor(*DEFAULTS.keys) # getters n setters

    def initialize(params = {})
      params = params.transform_keys(&:to_sym)
      DEFAULTS.each do |attr, default|
        public_send("#{attr}=", params.fetch(attr, default.dup))
      end
      yield self if block_given?
      LoggerManager.log_processed_file("Item initialized: #{name}")
    end

    def to_h # to hash
      instance_variables.to_h do |var|
        [var.to_s.delete("@").to_sym, instance_variable_get(var)]
      end
    end

    def to_s # to string
      to_h.map { |key, value| "#{key}: #{value}" }.join(", ")
    rescue StandardError => e
      LoggerManager.log_error("Item#info failed: #{e.message}")
      "Item (unprintable)"
    end

    alias_method :info, :to_s

    def inspect
      fields = to_h.map { |key, value| "#{key}=#{value.inspect}" }.join(" ")
      "#<#{self.class.name} #{fields}>"
    end

    def update
      yield self if block_given?
      LoggerManager.log_processed_file("Item updated: #{name}")
      self
    end

    # comparable (price)
    def <=>(other)
      return nil unless other.is_a?(Item)
      price.to_f <=> other.price.to_f
    end

    # all fields
    def ==(other)
      other.is_a?(Item) && to_h == other.to_h
    end

    def self.generate_fake
      new(
        name: Faker::Book.title,
        price: Faker::Commerce.price(range: 100.0..700.0),
        description: Faker::Lorem.sentence,
        category: Faker::Book.genre,
        image_path: "output/images/#{Faker::Internet.slug}.jpg",
        url: Faker::Internet.url,
        rating: rand(1..5),
        availability: ["In stock", "Out of stock"].sample
      )
    end
  end
end