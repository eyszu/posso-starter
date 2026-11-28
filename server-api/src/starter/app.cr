require "spectre"
require "db"
require "pg"

require "./config"
require "./models"
require "./security"
require "./mailer"
require "./repos"
require "./uploads"
require "./views"
require "./auth"
require "./migrator"
require "./routes/accounts"
require "./routes/posts"

module Starter
  VERSION = "0.1.0"

  # Wires config + database + mailer into a Spectre app. Kept free of side
  # effects (no listening) so specs can call `app.request(...)` directly.
  def self.build_app(config : Config, db : DB::Database, mailer : Mailer) : Spectre::App
    users = Repos::Users.new(db)
    sessions = Repos::Sessions.new(db)
    posts = Repos::Posts.new(db)

    app = Spectre.new
    app.max_body = 1_048_576 # JSON bodies; uploads have their own limit (MAX_UPLOAD_MB)

    app.use Spectre::Middleware.logger
    app.use do |req, res, nxt|
      res.header("X-Content-Type-Options", "nosniff")
      nxt.call
    end
    app.use "/api", Spectre::Middleware.cors(origin: config.cors_origin)

    # Uploaded images are served from /uploads/<random>.<ext>
    Dir.mkdir_p(config.upload_dir)
    app.static "/uploads", config.upload_dir, max_age: 86_400

    app.get "/" do |req, res|
      res.json({name: config.app_name, version: VERSION, status: "ok"})
    end

    app.get "/health" do |req, res|
      db.scalar("SELECT 1")
      res.json({status: "ok"})
    end

    app.mount "/", Routes::Accounts.new(config, users, sessions, mailer).router
    app.mount "/", Routes::Posts.new(config, sessions, posts).router

    app.not_found { |req, res| res.json({error: "Not found"}) }

    app.error do |ex, req, res|
      status = ex.is_a?(Spectre::HTTPError) ? ex.status : 500
      Spectre::LOG.error(exception: ex) { "#{req.method} #{req.path}" } if status >= 500
      res.status(status).json({error: status >= 500 ? "Internal Server Error" : ex.message})
    end

    app
  end
end
