require "sqlite3"
require "mongo"
require "fileutils"
require_relative "item"
require_relative "item_collection"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class DatabaseError < StandardError; end
  class UnsupportedDatabaseError < DatabaseError; end

  class DatabaseConnector
    ROOT = File.expand_path("..", __dir__)
    COLUMNS = Item::DEFAULTS.keys

    attr_reader :db, :config

    def initialize(config, adapter: nil)
      @config = config
      @adapter = (adapter || config.dig("database", "adapter")).to_s.downcase
      @db = nil
    end

    def connect_to_database
      case @adapter
      when "sqlite"
        connect_to_sqlite
      when "mongodb"
        connect_to_mongodb
      else
        message = "Unsupported database type: '#{@adapter}' (use sqlite or mongodb)"
        LoggerManager.log_error(message, :database)
        raise UnsupportedDatabaseError, message
      end
      LoggerManager.log_processed_file("Connected to #{@adapter}")
      self
    end

    def connected?
      !@db.nil?
    end

    def close_connection
      return false if @db.nil?
      @db.close
      @db = nil
      LoggerManager.log_processed_file("Database connection closed (#{@adapter})")
      true
    rescue StandardError => e
      LoggerManager.log_error("close_connection failed: #{e.message}", :database)
      @db = nil
      false
    end

    #####################################################################################

    def save_item(item)
      ensure_connected!
      validate_item!(item)
      if sqlite?
        values = COLUMNS.map do |column|
          item.public_send(column)
        end
        @db.execute(upsert_sql, values)
      else
        document = item.to_h.transform_keys(&:to_s)
        @db[:items].replace_one({ "url" => item.url }, document, upsert: true)
      end
      LoggerManager.log_processed_file("Saved item (#{@adapter}): #{item.name}")
      true
    rescue SQLite3::Exception, Mongo::Error => e
      message = "save_item failed for #{item.url}: #{e.message}"
      LoggerManager.log_error(message, :database)
      raise DatabaseError, message
    end

    def save_collection(collection)
      ensure_connected!
      before = count_items
      collection.each do |item|
        save_item(item)
      end
      inserted = count_items - before
      { processed: collection.size, inserted: inserted, updated: collection.size - inserted }
    end

    ###########################################################

    def count_items
      ensure_connected!
      if sqlite?
        @db.get_first_value("SELECT COUNT(*) FROM items")
      else
        @db[:items].count_documents({})
      end
    rescue SQLite3::Exception, Mongo::Error => e
      LoggerManager.log_error("count_items failed: #{e.message}", :database)
      raise DatabaseError, e.message
    end

    def load_items
      ensure_connected!
      collection = ItemCollection.new
      rows = if sqlite?
               @db.execute("SELECT #{COLUMNS.join(', ')} FROM items ORDER BY id")
             else
               @db[:items].find.sort(_id: 1).to_a
             end
      rows.each do |row|
        collection.add_item(row_to_item(row))
      end
      collection
    rescue SQLite3::Exception, Mongo::Error => e
      LoggerManager.log_error("load_items failed: #{e.message}", :database)
      raise DatabaseError, e.message
    end

    def find_by_url(url)
      ensure_connected!
      row = if sqlite?
              @db.get_first_row("SELECT #{COLUMNS.join(', ')} FROM items WHERE url = ?", [url])
            else
              @db[:items].find("url" => url).first
            end
      row.nil? ? nil : row_to_item(row)
    rescue SQLite3::Exception, Mongo::Error => e
      LoggerManager.log_error("find_by_url failed: #{e.message}", :database)
      raise DatabaseError, e.message
    end

    private

    def sqlite?
      @adapter == "sqlite"
    end

    def connect_to_sqlite
      relative_path = config.dig("database", "path") || "data/books.sqlite3"
      path = File.expand_path(relative_path, ROOT)
      FileUtils.mkdir_p(File.dirname(path))
      @db = SQLite3::Database.new(path)
      @db.results_as_hash = true
      create_table
    rescue SQLite3::Exception, SystemCallError => e
      message = "Cannot connect to SQLite: #{e.message}"
      LoggerManager.log_error(message, :database)
      raise DatabaseError, message
    end

    def connect_to_mongodb
      uri = config.dig("database", "mongodb", "uri")
      name = config.dig("database", "mongodb", "database")
      if uri.nil? || name.nil?
        raise DatabaseError, "MongoDB uri or database name is missing in config"
      end

      Mongo::Logger.logger.level = Logger::WARN
      @db = Mongo::Client.new(uri, database: name, server_selection_timeout: 5)
      @db.database.command(ping: 1) # failsif server not running
      @db[:items].indexes.create_one({ url: 1 }, unique: true)
    rescue Mongo::Error => e
      @db&.close
      @db = nil
      message = "Cannot connect to MongoDB: #{e.message}"
      LoggerManager.log_error(message, :database)
      raise DatabaseError, message
    end

    def create_table
      @db.execute(<<~SQL)
        CREATE TABLE IF NOT EXISTS items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          price REAL,
          description TEXT,
          category TEXT,
          image_path TEXT,
          url TEXT NOT NULL UNIQUE,
          rating INTEGER,
          availability TEXT,
          created_at TEXT DEFAULT CURRENT_TIMESTAMP,
          updated_at TEXT DEFAULT CURRENT_TIMESTAMP
        )
      SQL
    end

    def upsert_sql
      columns = COLUMNS.join(", ")
      placeholders = (["?"] * COLUMNS.size).join(", ")
      updates = (COLUMNS - [:url]).map do |column|
        "#{column} = excluded.#{column}"
      end.join(", ")
      "INSERT INTO items (#{columns}) VALUES (#{placeholders}) " \
        "ON CONFLICT(url) DO UPDATE SET #{updates}, updated_at = CURRENT_TIMESTAMP"
    end

    def row_to_item(row)
      attributes = COLUMNS.to_h do |column|
        [column, row[column.to_s]]
      end
      Item.new(attributes.compact)
    end

    def ensure_connected!
      raise DatabaseError, "Not connected. Call connect_to_database first." if @db.nil?
    end

    def validate_item!(item)
      unless item.is_a?(Item)
        raise ArgumentError, "Only Item objects can be saved, got #{item.class}"
      end
      if item.url.to_s.strip.empty?
        raise ArgumentError, "Item '#{item.name}' has no url, so it cannot be stored without duplicates"
      end
    end
  end
end