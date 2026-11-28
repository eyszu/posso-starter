require "./starter/config"
require "./starter/migrator"
require "pg"

# Usage: crystal run src/migrate.cr -- <up|down|status|new NAME>
dir = ENV.fetch("MIGRATIONS_DIR", "db/migrations")
command = ARGV[0]? || "status"

begin
  if command == "new"
    puts "created #{Starter::Migrator.create(dir, ARGV[1..].join(" "))}"
    exit 0
  end

  Starter::Dotenv.load
  url = ENV["DATABASE_URL"]? || raise Starter::ConfigError.new("DATABASE_URL is not set (see .env.example)")
  DB.open(url) do |db|
    migrator = Starter::Migrator.new(db, dir)
    case command
    when "up"
      applied = migrator.up
      if applied.empty?
        puts "Nothing to migrate."
      else
        applied.each { |m| puts "migrated  #{m.version}_#{m.name}" }
      end
    when "down"
      if m = migrator.down
        puts "rolled back  #{m.version}_#{m.name}"
      else
        puts "Nothing to roll back."
      end
    when "status"
      migrator.status.each { |(m, done)| puts "#{done ? "up  " : "down"}  #{m.version}_#{m.name}" }
    else
      STDERR.puts "Unknown command #{command.inspect}. Use: up | down | status | new NAME"
      exit 1
    end
  end
rescue ex : Starter::ConfigError | Starter::Migrator::Error
  STDERR.puts "error: #{ex.message}"
  exit 1
rescue ex : DB::ConnectionRefused
  STDERR.puts "error: cannot connect to the database: #{ex.cause.try(&.message) || ex.message}"
  exit 1
end
