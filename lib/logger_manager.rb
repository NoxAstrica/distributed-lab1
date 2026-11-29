require "logger" 
require "fileutils"

module MyApplicationMelnychuk
  class LoggerManager
    LOG_PATH = File.expand_path("../logs/app.log", __dir__)

    def self.logger
      @logger ||= begin
        FileUtils.mkdir_p(File.dirname(LOG_PATH))
        log = Logger.new(LOG_PATH, 3, 1_048_576)   # 3 files <= 1 MB
        log.formatter = proc do |severity, time, _program, message|
          "#{time.strftime('%Y-%m-%d %H:%M:%S')} [#{severity}] #{message}\n"
        end
        log
      end
    end

    def self.log_processed_file(message)
      logger.info(message)
    end

    # :network, :parsing or :database
    def self.log_error(message, category = nil)
      tag = category ? "[#{category.to_s.upcase}] " : ""
      logger.error("#{tag}#{message}")
    end

    def self.log_exception(context, error)
      logger.error("#{context}: #{error.class}: #{error.message}")
      logger.error("  " + Array(error.backtrace).first(8).join("\n  "))
    end

    def self.level=(name)
      logger.level = Logger.const_get(name.to_s.upcase)
    rescue NameError
      logger.level = Logger::INFO
    end
  end
end