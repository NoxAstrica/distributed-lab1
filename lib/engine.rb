require_relative "configurator"
require_relative "logger_manager"
require_relative "simple_website_parser"
require_relative "item_collection"
require_relative "database_connector"
require_relative "archiver"

module MyApplicationMelnychuk
  class Engine
    ROOT = File.expand_path("..", __dir__)

    METHODS = %w[
      run_website_parser run_save_to_sqlite run_save_to_json
      run_save_to_csv run_save_to_yaml run_save_to_mongodb
    ].freeze

    DEFAULT_METHODS = %w[run_website_parser run_save_to_sqlite run_save_to_json].freeze

    attr_reader :config, :collection, :summary

    def initialize(config: nil)
      @config = config
      @collection = nil
      @created_files = []
      @summary = { errors: [] }
    end

    ###############################################################################

    def run(config_params = nil)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      begin
        load_config
        initialize_logging

        LoggerManager.log_processed_file("Source: #{config.dig('source', 'url')}")

        params = config_params || config.dig("run", "methods") || DEFAULT_METHODS
        run_methods(params)
        create_archive if config.dig("run", "archive")

      rescue ConfigError => e
        LoggerManager.log_exception("Critical error", e)
        record_error("Cannot continue: #{e.message}")
      rescue StandardError => e
        LoggerManager.log_exception("Unexpected critical error", e)
        record_error("Something went wrong. Details are in logs/app.log")
      end

      summary[:seconds] = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1)
      print_summary
      summary
    end

    def load_config
      if @config.nil?
        @config = Configurator.load
      else
        Configurator.validate!(@config)
      end
      puts "Configuration loaded successfully"
      LoggerManager.log_processed_file("Engine: configuration ready")
      @config
    end

    def run_methods(config_params)
      Array(config_params).each do |name|
        name = name.to_s
        unless METHODS.include?(name)
          record_error("Method not found: #{name}")
          next
        end
        begin
          puts "-> #{name}"
          public_send(name)
        rescue StandardError => e
          LoggerManager.log_exception("#{name} failed", e)
          category = e.is_a?(DatabaseError) ? :database : nil
          record_error("#{name} failed: #{e.message}", category)
        end
      end
    end

    ##################################################################################
    # METHODS

    def run_website_parser
      parser = SimpleWebsiteParser.new(config)
      @collection = verify(parser.start_parse)
      puts "   collected #{collection.size} valid items"
    end

    def run_save_to_sqlite
      save_to_database("sqlite")
    end

    def run_save_to_mongodb
      save_to_database("mongodb")
    end

    def run_save_to_json
      return unless collection_ready?("run_save_to_json")
      track(collection.save_to_json(output_path("books.json")))
    end

    def run_save_to_csv
      return unless collection_ready?("run_save_to_csv")
      track(collection.save_to_csv(output_path("books.csv")))
    end

    def run_save_to_yaml
      return unless collection_ready?("run_save_to_yaml")
      track(collection.save_to_yml(output_path("yml")))
    end

    ####################################################################################
    private

    def save_to_database(adapter)
      return unless collection_ready?("run_save_to_#{adapter}")

      connection = DatabaseConnector.new(config, adapter: adapter)
      begin
        connection.connect_to_database
        result = connection.save_collection(collection)
        summary[adapter.to_sym] = result
        puts "   #{adapter}: #{result[:inserted]} new, #{result[:updated]} updated"
      ensure
        connection.close_connection
      end
    end

    def initialize_logging
      LoggerManager.level = config.dig("application", "log_level") || "info"
      LoggerManager.log_processed_file("Engine started (#{config.dig('application', 'name')})")
    end

    def verify(raw)
      valid = ItemCollection.new
      rejected = 0
      raw.each do |item|
        missing_name = item.name.to_s.strip.empty? || item.name == Item::DEFAULTS[:name]
        if missing_name || item.url.to_s.strip.empty?
          rejected += 1
          LoggerManager.log_error("Item rejected (no name or url): #{item.inspect}", :parsing)
        else
          valid.add_item(item)
        end
      end
      summary[:fetched] = raw.size
      summary[:rejected] = rejected
      valid
    end

    def collection_ready?(action)
      return true unless collection.nil? || collection.empty?
      record_error("#{action} skipped: no data (run_website_parser must run first and find items)")
      false
    end

    def output_path(name)
      File.join(ROOT, config.dig("output", "dir"), name)
    end

    def track(path)
      return if path.nil?
      @created_files << path
      puts "   saved: #{path.sub("#{ROOT}/", '')}"
    end

    def create_archive
      files = @created_files.dup
      files << File.expand_path(config.dig("database", "path"), ROOT)
      files << File.join(ROOT, config["media_dir"] || "media")

      archive_name = config.dig("run", "archive_name") || "results.zip"
      path = Archiver.new(output_path(archive_name)).create(files)
      summary[:archive] = path
      puts "   archive: #{path.sub("#{ROOT}/", '')}" if path
    end

    def record_error(message, category = nil)
      puts "   ERROR: #{message}"
      LoggerManager.log_error(message, category)
      summary[:errors] << message
    end

    def describe(result)
      result ? "#{result[:inserted]} new, #{result[:updated]} updated" : "not run"
    end

    def print_summary
      puts "\nSUMMARY"
      status = summary[:errors].empty? ? "ok" : "finished with #{summary[:errors].size} problem(s)"
      puts "Status:         #{status}"
      puts "Fetched:        #{summary[:fetched] || 0} (rejected: #{summary[:rejected] || 0})"
      puts "Saved to SQLite: #{describe(summary[:sqlite])}"
      puts "Saved to Mongo:  #{describe(summary[:mongodb])}"
      puts "Files created:  #{@created_files.size}"
      puts "Archive:        #{summary[:archive] || 'none'}"
      puts "Duration:       #{summary[:seconds]} s"

      saved_sqlite = (summary[:sqlite] || {})[:processed] || 0
      saved_mongo = (summary[:mongodb] || {})[:processed] || 0
      LoggerManager.log_processed_file(
        "Engine finished: #{status}; source=#{config&.dig('source', 'url')}; " \
        "received=#{summary[:fetched] || 0}; saved_sqlite=#{saved_sqlite}; " \
        "saved_mongodb=#{saved_mongo}; errors=#{summary[:errors].size}; #{summary[:seconds]} s"
      )
    end
  end
end