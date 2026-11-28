require "openssl"
require "digest/sha256"
require "crypto/subtle"
require "random/secure"

module Starter
  # Password hashing and token helpers using only Crystal's stdlib (OpenSSL).
  #
  # Passwords: PBKDF2-HMAC-SHA256, per-password random salt, stored as
  #   pbkdf2-sha256$<iterations>$<salt hex>$<hash hex>
  # so the work factor can be raised later without breaking old hashes.
  #
  # Tokens (email verification, API sessions): 256 random bits, handed to the
  # client once. Only the SHA-256 digest is stored, so a database leak does not
  # leak usable tokens.
  module Security
    SCHEME     = "pbkdf2-sha256"
    ITERATIONS = 210_000
    KEY_SIZE   =      32

    @@dummy_hash : String?

    def self.hash_password(password : String, iterations : Int32 = ITERATIONS) : String
      salt = Random::Secure.random_bytes(16)
      key = derive(password, salt, iterations)
      "#{SCHEME}$#{iterations}$#{salt.hexstring}$#{key.hexstring}"
    end

    def self.verify_password(password : String, stored : String) : Bool
      parts = stored.split('$')
      return false unless parts.size == 4 && parts[0] == SCHEME
      iterations = parts[1].to_i?
      salt = parts[2].hexbytes?
      expected = parts[3].hexbytes?
      return false unless iterations && salt && expected && iterations > 0

      Crypto::Subtle.constant_time_compare(derive(password, salt, iterations), expected)
    end

    # Burns the same CPU as a real check. Used when the email is unknown so
    # response time does not reveal which emails are registered.
    def self.fake_verify(password : String) : Nil
      dummy = (@@dummy_hash ||= hash_password("starter-dummy-password"))
      verify_password(password, dummy)
      nil
    end

    def self.random_token : String
      Random::Secure.hex(32)
    end

    def self.digest(token : String) : String
      Digest::SHA256.hexdigest(token)
    end

    private def self.derive(password : String, salt : Bytes, iterations : Int32) : Bytes
      OpenSSL::PKCS5.pbkdf2_hmac(password, salt, iterations, OpenSSL::Algorithm::SHA256, KEY_SIZE)
    end
  end
end
