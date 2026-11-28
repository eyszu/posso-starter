require "db"
require "./models"

module Starter
  # Data access is plain parameterised SQL. One small class per table.
  module Repos
    enum VerifyResult
      Verified
      Invalid
      Expired
    end

    class Users
      def initialize(@db : DB::Database)
      end

      def find_by_email(email : String) : User?
        @db.query_one?("SELECT #{USER_COLUMNS} FROM users WHERE email = $1", email, as: User)
      end

      # Returns the new id, or nil if the email is already taken.
      def create(email : String, password_hash : String) : Int64?
        @db.query_one?(
          "INSERT INTO users (email, password_hash) VALUES ($1, $2) " \
          "ON CONFLICT (email) DO NOTHING RETURNING id",
          email, password_hash, as: Int64)
      end

      def add_verification(user_id : Int64, token_hash : String, expires_at : Time) : Nil
        @db.exec(
          "INSERT INTO email_verifications (user_id, token_hash, expires_at) VALUES ($1, $2, $3)",
          user_id, token_hash, expires_at)
      end

      # Consumes a verification token (single use) and marks the email verified.
      def verify_email(token_hash : String) : VerifyResult
        result = VerifyResult::Invalid
        @db.transaction do |tx|
          cn = tx.connection
          row = cn.query_one?(
            "DELETE FROM email_verifications WHERE token_hash = $1 RETURNING user_id, expires_at",
            token_hash, as: {Int64, Time})
          if row
            user_id, expires_at = row
            if expires_at < Time.utc
              result = VerifyResult::Expired
            else
              cn.exec("UPDATE users SET email_verified_at = COALESCE(email_verified_at, now()) WHERE id = $1", user_id)
              cn.exec("DELETE FROM email_verifications WHERE user_id = $1", user_id)
              result = VerifyResult::Verified
            end
          end
        end
        result
      end
    end

    class Sessions
      def initialize(@db : DB::Database)
      end

      def create(user_id : Int64, token_hash : String, expires_at : Time) : Nil
        @db.exec("DELETE FROM sessions WHERE user_id = $1 AND expires_at < now()", user_id)
        @db.exec(
          "INSERT INTO sessions (user_id, token_hash, expires_at) VALUES ($1, $2, $3)",
          user_id, token_hash, expires_at)
      end

      def find_user(token_hash : String) : User?
        @db.query_one?(
          "SELECT u.id, u.email, u.password_hash, u.email_verified_at, u.created_at " \
          "FROM sessions s JOIN users u ON u.id = s.user_id " \
          "WHERE s.token_hash = $1 AND s.expires_at > now()",
          token_hash, as: User)
      end

      def delete(token_hash : String) : Nil
        @db.exec("DELETE FROM sessions WHERE token_hash = $1", token_hash)
      end
    end

    class Posts
      def initialize(@db : DB::Database)
      end

      def create(user_id : Int64, title : String, body : String, image_path : String?) : Post
        @db.query_one(
          "INSERT INTO posts (user_id, title, body, image_path) VALUES ($1, $2, $3, $4) " \
          "RETURNING #{POST_COLUMNS}",
          user_id, title, body, image_path, as: Post)
      end

      def find(id : Int64) : Post?
        @db.query_one?("SELECT #{POST_COLUMNS} FROM posts WHERE id = $1", id, as: Post)
      end

      # Newest first. `before` is a keyset cursor (the last id of the previous page).
      def list(limit : Int32, before : Int64? = nil) : Array(Post)
        @db.query_all(
          "SELECT #{POST_COLUMNS} FROM posts WHERE ($1::bigint IS NULL OR id < $1::bigint) " \
          "ORDER BY id DESC LIMIT $2",
          before, limit, as: Post)
      end
    end
  end
end
