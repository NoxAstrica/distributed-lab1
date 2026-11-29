require "mechanize"
require "fileutils"
require "uri"
require_relative "item"
require_relative "item_collection"
require_relative "logger_manager"

module MyApplicationMelnychuk
  class SimpleWebsiteParser
    ROOT = File.expand_path("..", __dir__)
    RATING_WORDS = { "One" => 1, "Two" => 2, "Three" => 3, "Four" => 4, "Five" => 5 }.freeze
    REQUIRED_SELECTORS = %w[product_link next_page name price description image category rating availability].freeze

    attr_reader :config, :agent, :item_collection

    def initialize(config)
      @config = config
      validate_config!
      @agent = build_agent
      @item_collection = ItemCollection.new
      @collection_mutex = Mutex.new
      @throttle_mutex = Mutex.new
      @last_request_at = nil
      LoggerManager.log_processed_file("SimpleWebsiteParser created")
    end

    def start_parse
      start_url = config.dig("source", "url")
      LoggerManager.log_processed_file("Parsing started: #{start_url}")

      unless check_url_response(start_url)
        LoggerManager.log_error("Start page is not available: #{start_url}", :network)
        return item_collection
      end

      links = collect_links(start_url)
      if links.empty?
        LoggerManager.log_error("No product links found. The page structure may have changed.", :parsing)
        return item_collection
      end

      LoggerManager.log_processed_file("Found #{links.size} product links")
      parse_in_threads(links)
      LoggerManager.log_processed_file("Parsing finished: #{item_collection.size} items collected")
      item_collection
    end

    ###########################################################################################

    def extract_products_links(page)
      nodes = page.search(selector("product_link"))
      links = []
      nodes.each do |node|
        href = node["href"]
        links << absolute_url(page, href) unless href.nil?
      end
      links
    end

    def parse_product_page(product_link, agent = @agent)
      page = fetch_page(product_link, agent)
      return nil if page.nil?

      name = extract_product_name(page)
      if name.nil?
        LoggerManager.log_error("Product skipped (no name found): #{product_link}", :parsing)
        return nil
      end

      category = extract_product_category(page)
      image_url = extract_product_image(page)

      item = Item.new(
        {
          name: name,
          price: extract_product_price(page),
          description: extract_product_description(page),
          category: category,
          image_path: download_image(image_url, category, name, agent),
          url: product_link,
          rating: extract_product_rating(page),
          availability: extract_product_availability(page)
        }.compact
      )

      @collection_mutex.synchronize do
        item_collection.add_item(item)
      end
      LoggerManager.log_processed_file("Parsed product: #{name}")
      item
    rescue StandardError => e
      LoggerManager.log_error("parse_product_page failed for #{product_link}: #{e.message}", :parsing)
      nil
    end

    def extract_product_name(product)
      text_for(product, "name")
    end

    def extract_product_price(product)
      text = text_for(product, "price")
      return nil if text.nil?
      text.gsub(/[^\d.]/, "").to_f
    end

    def extract_product_description(product)
      text_for(product, "description", required: false)
    end

    def extract_product_image(product)
      node = product.at(selector("image"))
      if node.nil? || node["src"].nil?
        LoggerManager.log_error("Image not found on #{product.uri}", :parsing)
        return nil
      end
      absolute_url(product, node["src"])
    end

    def extract_product_category(product)
      text_for(product, "category")
    end

    def extract_product_rating(product)
      node = product.at(selector("rating"))
      return nil if node.nil?
      word = node["class"].to_s.split.find do |css_class|
        RATING_WORDS.key?(css_class)
      end
      RATING_WORDS[word]
    end

    def extract_product_availability(product)
      text = text_for(product, "availability", required: false)
      return nil if text.nil?
      text.gsub(/\s+/, " ")
    end

    # ---------- network ----------

    def check_url_response(url)
      throttle
      response = agent.head(url)
      response.code.to_i == 200
    rescue Mechanize::ResponseCodeError => e
      LoggerManager.log_error("check_url_response: HTTP #{e.response_code} for #{url}", :network)
      false
    rescue StandardError => e
      LoggerManager.log_error("check_url_response failed for #{url}: #{e.message}", :network)
      false
    end

    private

    def validate_config!
      raise ArgumentError, "config must be a Hash" unless config.is_a?(Hash)
      raise ArgumentError, "source.url is missing in config" if config.dig("source", "url").nil?
      missing = REQUIRED_SELECTORS.reject do |key|
        config.dig("selectors", key)
      end
      raise ArgumentError, "Missing selectors in config: #{missing.join(', ')}" unless missing.empty?
    end

    def selector(key)
      config.dig("selectors", key)
    end

    def build_agent
      new_agent = Mechanize.new
      new_agent.user_agent = config.dig("source", "user_agent") || "StudyProject/1.0"
      timeout = config.dig("source", "timeout") || 15
      new_agent.open_timeout = timeout
      new_agent.read_timeout = timeout
      new_agent.max_history = 0
      new_agent
    end

    def fetch_page(url, agent = @agent)
      throttle
      page = agent.get(url)
      return page if page.is_a?(Mechanize::Page)
      LoggerManager.log_error("Not an HTML page: #{url}", :network)
      nil
    rescue Mechanize::ResponseCodeError => e
      LoggerManager.log_error("HTTP #{e.response_code} for #{url}", :network)
      nil
    rescue StandardError => e
      LoggerManager.log_error("Network error for #{url}: #{e.message}", :network)
      nil
    end

    def throttle
      delay = config.dig("source", "delay") || 1
      @throttle_mutex.synchronize do
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        unless @last_request_at.nil?
          wait = @last_request_at + delay - now
          sleep(wait) if wait > 0
        end
        @last_request_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end

    def collect_links(start_url)
      links = []
      url = start_url
      max_pages = config.dig("source", "max_pages") || 1

      max_pages.times do
        page = fetch_page(url)
        break if page.nil?

        links.concat(extract_products_links(page))

        next_node = page.at(selector("next_page"))
        break if next_node.nil?
        url = absolute_url(page, next_node["href"])
      end
      links.uniq
    end

    def parse_in_threads(links)
      queue = Queue.new
      links.each do |link|
        queue << link
      end

      thread_count = config["threads"] || 3
      workers = Array.new(thread_count) do |index|
        Thread.new do
          worker_agent = build_agent
          LoggerManager.log_processed_file("Worker #{index + 1} started")
          loop do
            link = next_link(queue)
            break if link.nil?
            parse_product_page(link, worker_agent)
          end
          LoggerManager.log_processed_file("Worker #{index + 1} finished")
        end
      end
      workers.each(&:join)
    end

    def next_link(queue)
      queue.pop(true)
    rescue ThreadError
      nil
    end

    def text_for(page, key, required: true)
      node = page.at(selector(key))
      if node.nil?
        message = "Selector '#{selector(key)}' (#{key}) found nothing on #{page.uri}"
        if required
          LoggerManager.log_error(message, :parsing)
        else
          LoggerManager.log_processed_file("#{message} (optional)")
        end
        return nil
      end
      node.text.strip
    end

    def absolute_url(page, href)
      URI.join(page.uri.to_s, href).to_s
    end

    # ---------- images ----------

    def media_dir
      File.join(ROOT, config["media_dir"] || "media")
    end

    def slug(text)
      result = text.to_s.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/\A_+|_+\z/, "")
      result = "unnamed" if result.empty?
      result[0, 80]
    end

    def download_image(image_url, category, name, agent)
      return "" if image_url.nil?

      directory = File.join(media_dir, slug(category || "uncategorized"))
      FileUtils.mkdir_p(directory)

      extension = File.extname(URI.parse(image_url).path)
      extension = ".jpg" if extension.empty?
      path = File.join(directory, "#{slug(name)}#{extension}")

      throttle
      agent.get(image_url).save!(path)
      LoggerManager.log_processed_file("Image saved: #{path}")
      path.sub("#{ROOT}/", "")
    rescue StandardError => e
      LoggerManager.log_error("Image download failed for #{image_url}: #{e.message}", :network)
      ""
    end
  end
end