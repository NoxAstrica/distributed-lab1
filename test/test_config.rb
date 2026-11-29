require_relative "../lib/configurator"
include MyApplicationMelnychuk

config = Configurator.load
puts "Loaded OK: #{config.dig('application', 'name')}, #{config['threads']} threads"

broken = Marshal.load(Marshal.dump(config))
broken["source"].delete("url")
begin
  Configurator.validate!(broken)
  puts "FAIL: missing url was not detected"
rescue ConfigError => e
  puts "PASS: #{e.message}"
end

begin
  Configurator.load("config/nope.yml")
  puts "FAIL: missing file was not detected"
rescue ConfigError => e
  puts "PASS: #{e.message}"
end