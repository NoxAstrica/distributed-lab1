require "rake"

desc "Run the full pipeline"
task :run do
  ruby "main.rb"
end

desc "Run all test scripts"
task :test do
  Dir.glob("test/test_*.rb").sort.each do |file|
    ruby file
  end
end

task default: :run