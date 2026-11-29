require "zip"
require "fileutils"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class Archiver
    ROOT = File.expand_path("..", __dir__)

    def initialize(archive_path)
      @archive_path = archive_path
    end

    # a list of file paths and/or directories
    def create(paths)
      files = expand(paths)
      if files.empty?
        LoggerManager.log_error("Archive skipped: no files to add")
        return nil
      end

      FileUtils.mkdir_p(File.dirname(@archive_path))
      File.delete(@archive_path) if File.exist?(@archive_path)

      Zip::File.open(@archive_path, create: true) do |zip|
        files.each do |file|
          zip.add(file.sub("#{ROOT}/", ""), file)
        end
      end
      LoggerManager.log_processed_file("Archive created: #{@archive_path} (#{files.size} files)")
      @archive_path
    rescue StandardError => e
      LoggerManager.log_error("Archive failed: #{e.message}")
      nil
    end

    private

    def expand(paths)
      paths.flat_map do |path|
        if File.directory?(path)
          Dir.glob(File.join(path, "**", "*")).select do |entry|
            File.file?(entry)
          end
        elsif File.file?(path)
          [path]
        else
          []
        end
      end
    end
  end
end