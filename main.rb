require_relative "lib/engine"

summary = MyApplicationSurname::Engine.new.run
exit(summary[:errors].empty? ? 0 : 1)