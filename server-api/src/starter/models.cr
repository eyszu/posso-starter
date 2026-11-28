require "db"
require "json"

module Starter
  UPLOADS_URL = "/uploads"

  # The database driver hands back times in the server's local zone; the API
  # always speaks UTC (RFC 3339, e.g. 2026-11-27T10:38:37Z).
  module UtcTime
    def self.to_json(value : Time, json : JSON::Builder) : Nil
      json.string(value.to_utc.to_rfc3339)
    end

    def self.from_json(pull : JSON::PullParser) : Time
      Time::Format::RFC_3339.parse(pull.read_string)
    end
  end

  # Plain structs mapped straight from SQL rows (`DB::Serializable` matches
  # result columns to getters by name). No ORM, no magic.
  struct User
    include DB::Serializable
    include JSON::Serializable

    getter id : Int64
    getter email : String
    @[JSON::Field(ignore: true)]
    getter password_hash : String
    @[JSON::Field(converter: Starter::UtcTime)]
    getter email_verified_at : Time?
    @[JSON::Field(converter: Starter::UtcTime)]
    getter created_at : Time

    def verified? : Bool
      !email_verified_at.nil?
    end
  end

  struct Post
    include DB::Serializable

    getter id : Int64
    getter user_id : Int64
    getter title : String
    getter body : String
    getter image_path : String?
    getter created_at : Time

    def image_url : String?
      image_path.try { |name| "#{UPLOADS_URL}/#{name}" }
    end

    def to_json(json : JSON::Builder) : Nil
      json.object do
        json.field "id", id
        json.field "user_id", user_id
        json.field "title", title
        json.field "body", body
        json.field "image_url", image_url
        json.field "created_at", created_at.to_utc.to_rfc3339
      end
    end
  end

  # Column list shared by the queries that return a `User` / `Post`.
  USER_COLUMNS = "id, email, password_hash, email_verified_at, created_at"
  POST_COLUMNS = "id, user_id, title, body, image_path, created_at"
end
