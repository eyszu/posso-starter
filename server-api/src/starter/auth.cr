require "./models"
require "./repos"
require "./security"

# Typed per-request data, as suggested by the Spectre README.
class Spectre::Request
  property current_user : Starter::User?
end

module Starter
  module Auth
    # Pulls the token out of `Authorization: Bearer <token>`.
    def self.bearer_token(req : Spectre::Request) : String?
      header = req.header("Authorization")
      return nil unless header && header.size > 7 && header[0, 7].downcase == "bearer "
      token = header[7..].strip
      token.empty? ? nil : token
    end

    # Middleware: 401 unless the request carries a valid, unexpired session token.
    # On success `req.current_user` is set.
    def self.require_user(sessions : Repos::Sessions) : Spectre::Layer
      Spectre.layer do |req, res, nxt|
        token = bearer_token(req)
        user = token ? sessions.find_user(Security.digest(token)) : nil
        if user
          req.current_user = user
          nxt.call
        else
          res.header("WWW-Authenticate", %(Bearer realm="api"))
            .status(401)
            .json({error: "Authentication required"})
        end
      end
    end
  end
end
