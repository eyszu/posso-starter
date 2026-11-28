require "./spec_helper"
require "file_utils"

# End-to-end specs against a real PostgreSQL database, run in-memory through
# `app.request` (no sockets). They WIPE the target database's tables, so point
# TEST_DATABASE_URL at a throwaway database:
#
#   TEST_DATABASE_URL=postgres://starter:starter@localhost:5432/starter_test crystal spec
TEST_DB_URL = ENV["TEST_DATABASE_URL"]?

private def json_headers(token : String? = nil) : HTTP::Headers
  headers = HTTP::Headers{"Content-Type" => "application/json"}
  headers["Authorization"] = "Bearer #{token}" if token
  headers
end

private def multipart(token : String, fields : Hash(String, String), file : {String, Bytes}? = nil) : {String, HTTP::Headers}
  io = IO::Memory.new
  content_type = ""
  HTTP::FormData.build(io) do |form|
    fields.each { |k, v| form.field(k, v) }
    file.try { |(name, data)| form.file("image", IO::Memory.new(data), HTTP::FormData::FileMetadata.new(filename: name)) }
    content_type = form.content_type
  end
  body = io.to_s
  # Real clients always send Content-Length; the in-memory request does not add it.
  {body, HTTP::Headers{"Content-Type" => content_type, "Authorization" => "Bearer #{token}",
                       "Content-Length" => body.bytesize.to_s}}
end

PNG_1PX = Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]

describe "API" do
  test_url = TEST_DB_URL
  if test_url.nil?
    pending "integration specs (set TEST_DATABASE_URL to run them)"
  else
    db = DB.open(test_url)
    upload_dir = File.join(Dir.tempdir, "starter-spec-#{Random::Secure.hex(4)}")
    mail = IO::Memory.new
    config = nil.as(Starter::Config?)
    app = nil.as(Spectre::App?)

    before_all do
      ENV["DATABASE_URL"] = test_url
      ENV["UPLOAD_DIR"] = upload_dir
      ENV["PASSWORD_MIN_LENGTH"] = "8"
      migrator = Starter::Migrator.new(db, "db/migrations")
      while migrator.down; end
      migrator.up
      config = Starter::Config.new
      app = Starter.build_app(config.not_nil!, db, Starter::ConsoleMailer.new(mail))
    end

    after_all do
      FileUtils.rm_rf(upload_dir)
      db.close
    end

    before_each do
      db.exec("TRUNCATE users RESTART IDENTITY CASCADE")
      mail.clear
      FileUtils.rm_rf(upload_dir)
      Dir.mkdir_p(upload_dir)
    end

    register = ->(email : String) {
      app.not_nil!.request("POST", "/api/register", %({"email":"#{email}","password":"password123"}), json_headers)
    }
    verification_token = -> { mail.to_s[/token=([0-9a-f]+)/, 1] }
    login = ->(email : String) {
      res = app.not_nil!.request("POST", "/api/login", %({"email":"#{email}","password":"password123"}), json_headers)
      {res, res.status_code == 200 ? JSON.parse(res.body)["token"].as_s : ""}
    }

    it "registers, logs the verification link, renders the ECR page, then logs in" do
      res = register.call("Ann@Example.com")
      res.status_code.should eq 201
      JSON.parse(res.body)["user"]["email"].should eq "ann@example.com"
      mail.to_s.should contain "To:      ann@example.com"

      # Not allowed to log in until verified.
      login.call("ann@example.com")[0].status_code.should eq 403

      page = app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      page.status_code.should eq 200
      page.headers["Content-Type"].should start_with "text/html"
      page.body.should contain "<h1>Email verified</h1>"

      # Single use.
      again = app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      again.status_code.should eq 400
      again.body.should contain "Invalid link"

      res, token = login.call("ann@example.com")
      res.status_code.should eq 200
      me = app.not_nil!.request("GET", "/api/me", nil, json_headers(token))
      JSON.parse(me.body)["email"].should eq "ann@example.com"
      me.body.should_not contain "password"
    end

    it "rejects duplicates, weak input and wrong passwords" do
      register.call("dup@example.com").status_code.should eq 201
      register.call("DUP@example.com").status_code.should eq 409
      app.not_nil!.request("POST", "/api/register", %({"email":"x","password":"password123"}), json_headers).status_code.should eq 422
      app.not_nil!.request("POST", "/api/register", %({"email":"a@b.co","password":"short"}), json_headers).status_code.should eq 422
      app.not_nil!.request("POST", "/api/register", %({"email":"a@b.co"}), json_headers).status_code.should eq 422
      app.not_nil!.request("POST", "/api/login", %({"email":"dup@example.com","password":"nope-nope"}), json_headers).status_code.should eq 401
      app.not_nil!.request("POST", "/api/login", %({"email":"ghost@example.com","password":"nope-nope"}), json_headers).status_code.should eq 401
    end

    it "answers 410 for an expired verification link" do
      register.call("old@example.com")
      db.exec("UPDATE email_verifications SET expires_at = now() - interval '1 minute'")
      page = app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      page.status_code.should eq 410
      page.body.should contain "Link expired"
      login.call("old@example.com")[0].status_code.should eq 403
    end

    it "resends a verification link without revealing whether the email exists" do
      register.call("again@example.com")
      mail.clear
      app.not_nil!.request("POST", "/api/resend-verification", %({"email":"again@example.com"}), json_headers).status_code.should eq 202
      mail.to_s.should contain "token="
      mail.clear
      app.not_nil!.request("POST", "/api/resend-verification", %({"email":"ghost@example.com"}), json_headers).status_code.should eq 202
      mail.to_s.should be_empty
    end

    it "logs out by deleting the session" do
      register.call("out@example.com")
      app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      _, token = login.call("out@example.com")
      app.not_nil!.request("POST", "/api/logout", nil, json_headers(token)).status_code.should eq 204
      app.not_nil!.request("GET", "/api/me", nil, json_headers(token)).status_code.should eq 401
    end

    it "creates a post with an uploaded image and serves it" do
      register.call("blog@example.com")
      app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      _, token = login.call("blog@example.com")

      body, headers = multipart(token, {"title" => "Hello", "body" => "World"}, {"cat.png", PNG_1PX})
      res = app.not_nil!.request("POST", "/api/posts", body, headers)
      res.status_code.should eq 201
      post = JSON.parse(res.body)
      post["title"].should eq "Hello"
      url = post["image_url"].as_s
      url.should match(/\A\/uploads\/[0-9a-f]{32}\.png\z/)
      Dir.children(upload_dir).size.should eq 1

      app.not_nil!.request("GET", url).tap do |img|
        img.status_code.should eq 200
        img.headers["Content-Type"].should eq "image/png"
        img.body.to_slice.should eq PNG_1PX
      end

      list = JSON.parse(app.not_nil!.request("GET", "/api/posts").body)
      list["posts"].as_a.size.should eq 1
      app.not_nil!.request("GET", "/api/posts/#{post["id"]}").status_code.should eq 200

      # Text-only posts are fine too.
      body, headers = multipart(token, {"title" => "No pic", "body" => "text"})
      JSON.parse(app.not_nil!.request("POST", "/api/posts", body, headers).body)["image_url"].raw.should be_nil
    end

    it "refuses bad posts and cleans up after itself" do
      register.call("bad@example.com")
      app.not_nil!.request("GET", "/verify?token=#{verification_token.call}")
      _, token = login.call("bad@example.com")

      # Not an image, whatever the filename claims.
      body, headers = multipart(token, {"title" => "t", "body" => "b"}, {"evil.png", "<?php ?>".to_slice})
      app.not_nil!.request("POST", "/api/posts", body, headers).status_code.should eq 422
      # Missing title.
      body, headers = multipart(token, {"body" => "b"}, {"cat.png", PNG_1PX})
      app.not_nil!.request("POST", "/api/posts", body, headers).status_code.should eq 422
      # Nothing was kept on disk, nothing in the table.
      Dir.children(upload_dir).should be_empty
      db.scalar("SELECT count(*) FROM posts").as(Int64).should eq 0

      # Anonymous and JSON-bodied requests.
      body, _ = multipart(token, {"title" => "t", "body" => "b"})
      app.not_nil!.request("POST", "/api/posts", body, HTTP::Headers{"Content-Type" => "multipart/form-data; boundary=x", "Content-Length" => body.bytesize.to_s}).status_code.should eq 401
      app.not_nil!.request("POST", "/api/posts", "{}", json_headers(token)).status_code.should eq 415
    end
  end
end
