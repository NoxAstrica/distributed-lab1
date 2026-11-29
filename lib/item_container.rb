require_relative "item"
require_relative "logger_manager"

module MyApplicationMelnychuk
  module ItemContainer
    VERSION = "1.0.0"

    module ClassMethods
      def class_info
        "#{name} version #{VERSION}"
      end

      def objects_created
        @objects_created ||= 0
      end

      def increment_objects_created
        @objects_created = objects_created + 1
      end
    end

    module InstanceMethods
      def add_item(item)
        unless item.is_a?(Item)
          LoggerManager.log_error("add_item rejected: #{item.inspect} is not an Item")
          raise ArgumentError, "Only Item objects can be added, got #{item.class}"
        end
        @items << item
        LoggerManager.log_processed_file("Added item: #{item.name}")
        item
      end

      def remove_item(item)
        removed = @items.delete(item)
        if removed
          LoggerManager.log_processed_file("Removed item: #{removed.name}")
        else
          LoggerManager.log_error("remove_item: item not found")
        end
        removed
      end

      def delete_items
        count = @items.size
        @items.clear
        LoggerManager.log_processed_file("Deleted all items (#{count})")
        self
      end

      # call collection.show_all_items without defining
      def method_missing(name, *args, &block)
        if name == :show_all_items
          if @items.empty?
            puts "Collection is empty"
          else
            @items.each { |item| puts item.info }
          end
        else
          super
        end
      end

      def respond_to_missing?(name, include_private = false)
        name == :show_all_items || super
      end
    end

    def self.included(class_instance)
      class_instance.extend(ClassMethods)
      class_instance.include(InstanceMethods)
    end
  end
end