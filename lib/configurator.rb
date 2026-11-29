require "yaml"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class ConfigError < StandardError; end

  class Configurator
    ROOT = File.expand_path("..", __dir__)
    DEFAULT_PATH = File.join(ROOT, "config", "settings.yml")
    LOCAL_PATH = File.join(ROOT, "config", "settings.local.yml")

    REQUIRED = [
      %w[source url],
      %w[source delay],
      %w[threads],
      %w[media_dir],
      %w[database adapter],
      %w[database path],
      %w[selectors product_link],
      %w[selectors name],
      %w[selectors price],
      %w[output dir]
    ].freeze

    def self.load(path = DEFAULT_PATH)
      raise ConfigError, "Config file not found: #{path}" unless File.exist?(path)

      config = read_yaml(path)
      if File.exist?(LOCAL_PATH)
        config = deep_merge(config, read_yaml(LOCAL_PATH))
        LoggerManager.log_processed_file("Local config overrides applied")
      end

      validate!(config)
      LoggerManager.log_processed_file("Configuration loaded from #{path}")
      config
    end

    def self.read_yaml(path)
      data = YAML.safe_load(File.read(path))
      raise ConfigError, "Config is empty or not a mapping: #{path}" unless data.is_a?(Hash)
      data
    rescue Psych::SyntaxError => e
      raise ConfigError, "Invalid YAML in #{path}: #{e.message}"
    end

    def self.validate!(config)
      missing = REQUIRED.reject do |keys|
        value = config.dig(*keys)
        !value.nil? && value.to_s.strip != ""
      end
      unless missing.empty?
        names = missing.map { |keys| keys.join(".") }.join(", ")
        LoggerManager.log_error("Missing config parameters: #{names}")
        raise ConfigError, "Missing mandatory parameters: #{names}"
      end

      unless config.dig("source", "url").to_s.start_with?("http")
        raise ConfigError, "source.url must start with http:// or https://"
      end
      unless config["threads"].is_a?(Integer) && config["threads"] > 0
        raise ConfigError, "threads must be a positive whole number"
      end
      unless config.dig("source", "delay").is_a?(Numeric) && config.dig("source", "delay") >= 0
        raise ConfigError, "source.delay must be a number >= 0"
      end
      unless %w[sqlite mongodb].include?(config.dig("database", "adapter"))
        raise ConfigError, "database.adapter must be sqlite or mongodb"
      end
      true
    end

    def self.deep_merge(base, override)
      base.merge(override) do |_key, old, new|
        old.is_a?(Hash) && new.is_a?(Hash) ? deep_merge(old, new) : new
      end
    end

    private_class_method :read_yaml, :deep_merge
  end
end