module Starter
  # Minimal `.env` reader. Real environment variables always win, so the same
  # build works unchanged in Docker / systemd / CI where the env is injected.
  #
  # Supported: `KEY=value`, `export KEY=value`, `"double"` and `'single'` quoted
  # values, full-line `# comments` and trailing ` # comments` on unquoted values.
  module Dotenv
    def self.load(path : String = ".env") : Nil
      return unless File.file?(path)
      parse(File.read(path)).each do |key, value|
        ENV[key] = value unless ENV.has_key?(key)
      end
    end

    def self.parse(text : String) : Hash(String, String)
      result = {} of String => String
      text.each_line do |raw|
        line = raw.strip
        next if line.empty? || line.starts_with?('#')
        line = line.lchop("export ").lstrip
        idx = line.index('=')
        next unless idx
        key = line[0, idx].strip
        next unless key.matches?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)
        result[key] = parse_value(line[idx + 1..].strip)
      end
      result
    end

    private def self.parse_value(value : String) : String
      if value.size >= 2 && value.starts_with?('"') && value.ends_with?('"')
        value[1..-2].gsub("\\n", "\n").gsub("\\\"", "\"").gsub("\\\\", "\\")
      elsif value.size >= 2 && value.starts_with?('\'') && value.ends_with?('\'')
        value[1..-2]
      else
        (value.split(" #", 2).first? || "").strip
      end
    end
  end

  class ConfigError < Exception
  end

  # All settings come from the environment (optionally seeded from `.env`).
  class Config
    getter app_name : String
    getter env : String
    getter host : String
    getter port : Int32
    getter app_url : String
    getter database_url : String
    getter cors_origin : String
    getter session_ttl : Time::Span
    getter verification_ttl : Time::Span
    getter password_min_length : Int32
    getter upload_dir : String
    getter max_upload_bytes : Int64

    def self.load(dotenv_path : String = ".env") : Config
      Dotenv.load(dotenv_path)
      new
    end

    def initialize
      @app_name = ENV.fetch("APP_NAME", "Starter")
      @env = ENV.fetch("APP_ENV", "development")
      @host = ENV.fetch("HOST", "0.0.0.0")
      @port = int("PORT", 3000)
      @app_url = ENV.fetch("APP_URL", "http://localhost:#{@port}").rstrip('/')
      @database_url = ENV["DATABASE_URL"]? || raise ConfigError.new("DATABASE_URL is not set (see .env.example)")
      @cors_origin = ENV.fetch("CORS_ORIGIN", "*")
      @session_ttl = int("SESSION_TTL_HOURS", 720).hours
      @verification_ttl = int("VERIFICATION_TTL_HOURS", 24).hours
      @password_min_length = int("PASSWORD_MIN_LENGTH", 8)
      @upload_dir = File.expand_path(ENV.fetch("UPLOAD_DIR", "./public/uploads"))
      @max_upload_bytes = int("MAX_UPLOAD_MB", 5).to_i64 * 1024 * 1024
    end

    def production? : Bool
      @env == "production"
    end

    private def int(name : String, default : Int32) : Int32
      raw = ENV[name]?
      return default if raw.nil? || raw.strip.empty?
      raw.strip.to_i? || raise ConfigError.new("#{name} must be an integer, got #{raw.inspect}")
    end
  end
end
