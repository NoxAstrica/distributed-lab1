require "json"
require "csv"
require "yaml"
require "fileutils"
require_relative "item"
require_relative "item_container"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class ItemCollection
    include Enumerable
    include ItemContainer

    ROOT = File.expand_path("..", __dir__)

    attr_reader :items

    def initialize
      @items = []
      self.class.increment_objects_created
      LoggerManager.log_processed_file("ItemCollection created")
    end

    def each(&block)
      return enum_for(:each) unless block_given?
      @items.each(&block)
    end

    def size
      @items.size
    end

    def empty?
      @items.empty?
    end

    def generate_test_items(count = 5)
      count.times { add_item(Item.generate_fake) }
      LoggerManager.log_processed_file("Generated #{count} test items")
      self
    end

    ###############################################################################

    # map
    def values_of(attribute)
      attribute = check_attribute!(attribute)
      map do |item|
        item.public_send(attribute)
      end
    end

    # select
    def where(attribute, value)
      attribute = check_attribute!(attribute)
      select do |item|
        item.public_send(attribute) == value
      end
    end

    # reject
    def where_not(attribute, value)
      attribute = check_attribute!(attribute)
      reject do |item|
        item.public_send(attribute) == value
      end
    end

    # find
    def find_by(attribute, text)
      attribute = check_attribute!(attribute, Item::TEXT_ATTRIBUTES)
      find do |item|
        item.public_send(attribute).to_s.downcase.include?(text.to_s.downcase)
      end
    end

    # reduce
    def sum_of(attribute)
      attribute = check_attribute!(attribute, Item::NUMERIC_ATTRIBUTES)
      reduce(0.0) do |sum, item|
        sum + item.public_send(attribute).to_f
      end
    end

    # all? any? none?
    def all_match?(&condition)
      all?(&condition)
    end

    def any_match?(&condition)
      any?(&condition)
    end

    def none_match?(&condition)
      none?(&condition)
    end

    # count
    def count_where(attribute, value)
      attribute = check_attribute!(attribute)
      count do |item|
        item.public_send(attribute) == value
      end
    end

    # sort
    def sorted_by_price
      sort
    end

    def sorted_by(attribute)
      attribute = check_attribute!(attribute)
      sort_by do |item|
        item.public_send(attribute)
      end
    end

    # uniq
    def unique_values_of(attribute)
      values_of(attribute).uniq
    end

    ###############################################################################

    def save_to_file(path = File.join(ROOT, "output", "items.txt"))
      save(:save_to_file, path) { |file| file.write(map(&:to_s).join("\n")) }
    end

    def save_to_json(path = File.join(ROOT, "output", "items.json"))
      save(:save_to_json, path) { |file| file.write(JSON.pretty_generate(map(&:to_h))) }
    end

    def save_to_csv(path = File.join(ROOT, "output", "items.csv"))
      save(:save_to_csv, path) do |file|
        headers = first.to_h.keys
        csv = CSV.new(file)
        csv << headers
        each { |item| csv << item.to_h.values_at(*headers) }
      end
    end

    # file per item (folder)
    def save_to_yml(dir = File.join(ROOT, "output", "yml"))
      return skip_empty(:save_to_yml) if empty?
      FileUtils.mkdir_p(dir)
      each_with_index do |item, index|
        data = item.to_h.transform_keys(&:to_s)
        File.write(File.join(dir, format("item_%03d.yml", index + 1)), data.to_yaml)
      end
      LoggerManager.log_processed_file("Saved #{size} items to YAML files in #{dir}")
      dir
    rescue StandardError => e
      LoggerManager.log_error("save_to_yml failed: #{e.message}")
      raise
    end

    private

    def save(action, path)
      return skip_empty(action) if empty?
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "w") { |file| yield file }
      LoggerManager.log_processed_file("#{action}: saved #{size} items to #{path}")
      path
    rescue StandardError => e
      LoggerManager.log_error("#{action} failed: #{e.message}")
      raise
    end

    def skip_empty(action)
      LoggerManager.log_error("#{action} skipped: collection is empty")
      nil
    end

    def check_attribute!(attribute, allowed = Item::DEFAULTS.keys)
      attribute = attribute.to_sym
      unless allowed.include?(attribute)
        message = "Attribute '#{attribute}' is not allowed here. Allowed: #{allowed.join(', ')}"
        LoggerManager.log_error(message)
        raise ArgumentError, message
      end
      attribute
    end

  end
end