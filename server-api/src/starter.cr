require "./starter/app"

config = Starter::Config.load
Log.setup_from_env # honours LOG_LEVEL from .env / the environment

db = begin
  DB.open(config.database_url)
rescue ex : DB::ConnectionRefused
  abort "Cannot connect to the database: #{ex.cause.try(&.message) || ex.message}"
end

pending = begin
  Starter::Migrator.new(db).pending
rescue ex : DB::ConnectionRefused
  abort "Cannot connect to the database: #{ex.cause.try(&.message) || ex.message}"
end
unless pending.empty?
  Log.warn { "#{pending.size} pending migration(s): #{pending.map { |m| "#{m.version}_#{m.name}" }.join(", ")}. Run `make migrate`." }
end

app = Starter.build_app(config, db, Starter::ConsoleMailer.new)
puts "#{config.app_name} (#{config.env}) · uploads: #{config.upload_dir}"
app.listen config.port, config.host
db.close
