require_relative "lib/engine"

summary = MyApplicationMelnychuk::Engine.new.run
exit(summary[:errors].empty? ? 0 : 1)