require "../config"
require "../mailer"
require "../repos"
require "../security"
require "../views"
require "../auth"

module Starter
  module Routes
    struct Credentials
      include JSON::Serializable
      getter email : String
      getter password : String
    end

    struct EmailOnly
      include JSON::Serializable
      getter email : String
    end

    # Registration, email verification, login/logout.
    class Accounts
      EMAIL_RE = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

      def initialize(@config : Config, @users : Repos::Users, @sessions : Repos::Sessions, @mailer : Mailer)
      end

      def self.normalize_email(raw : String) : String
        raw.strip.downcase
      end

      def router : Spectre::Router
        router = Spectre::Router.new
        auth = Auth.require_user(@sessions)

        # POST /api/register  {"email": "...", "password": "..."}
        router.post "/api/register" do |req, res|
          creds = req.json(Credentials)
          email = Accounts.normalize_email(creds.email)
          validate_email!(email)
          validate_password!(creds.password)

          user_id = @users.create(email, Security.hash_password(creds.password)) ||
                    Spectre.halt(409, "Email is already registered")
          send_verification(user_id, email)

          res.status(201).json({
            message: "Registered. Open the verification link we emailed you " \
                     "(in development it is printed in the server console).",
            user: {id: user_id, email: email},
          })
        end

        # POST /api/resend-verification  {"email": "..."}
        router.post "/api/resend-verification" do |req, res|
          email = Accounts.normalize_email(req.json(EmailOnly).email)
          user = @users.find_by_email(email)
          send_verification(user.id, user.email) if user && !user.verified?
          # Same answer whether or not the email exists, so it cannot be probed.
          res.status(202).json({message: "If that address is registered and unverified, a new link was sent."})
        end

        # GET /verify?token=...   (opened from the email, renders an ECR page)
        router.get "/verify" do |req, res|
          token = req.query["token"]?.to_s.strip
          result = token.empty? ? Repos::VerifyResult::Invalid : @users.verify_email(Security.digest(token))

          page, status = case result
                         in .verified?
                           {Views::VerifyPage.new(@config.app_name, true, "Email verified",
                             "Your email address is confirmed. You can now sign in."), 200}
                         in .expired?
                           {Views::VerifyPage.new(@config.app_name, false, "Link expired",
                             "This verification link has expired. Request a new one and try again."), 410}
                         in .invalid?
                           {Views::VerifyPage.new(@config.app_name, false, "Invalid link",
                             "This verification link is invalid or has already been used."), 400}
                         end

          # The token is in the URL: keep it out of caches and Referer headers.
          res.header("Cache-Control", "no-store")
            .header("Referrer-Policy", "no-referrer")
            .header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
            .status(status)
            .html(page.to_s)
        end

        # POST /api/login  {"email": "...", "password": "..."}  ->  bearer token
        router.post "/api/login" do |req, res|
          creds = req.json(Credentials)
          email = Accounts.normalize_email(creds.email)
          user = @users.find_by_email(email)

          valid = if user
                    Security.verify_password(creds.password, user.password_hash)
                  else
                    Security.fake_verify(creds.password)
                    false
                  end
          Spectre.halt(401, "Invalid email or password") unless user && valid
          Spectre.halt(403, "Email not verified. Check your inbox for the verification link.") unless user.verified?

          token = Security.random_token
          expires_at = Time.utc + @config.session_ttl
          @sessions.create(user.id, Security.digest(token), expires_at)

          res.json({token: token, token_type: "Bearer", expires_at: expires_at, user: user})
        end

        # POST /api/logout   (Authorization: Bearer <token>)
        router.post "/api/logout", auth do |req, res|
          Auth.bearer_token(req).try { |token| @sessions.delete(Security.digest(token)) }
          res.send_status(204)
        end

        # GET /api/me
        router.get "/api/me", auth do |req, res|
          res.json(req.current_user)
        end

        router
      end

      private def send_verification(user_id : Int64, email : String) : Nil
        token = Security.random_token
        @users.add_verification(user_id, Security.digest(token), Time.utc + @config.verification_ttl)
        link = "#{@config.app_url}/verify?token=#{token}"
        @mailer.deliver_verification(email, link, @config.app_name, @config.verification_ttl)
      end

      private def validate_email!(email : String) : Nil
        Spectre.halt(422, "A valid email address is required") unless email.size <= 254 && email.matches?(EMAIL_RE)
      end

      private def validate_password!(password : String) : Nil
        min = @config.password_min_length
        Spectre.halt(422, "Password must be at least #{min} characters") if password.size < min
        Spectre.halt(422, "Password must be at most 256 characters") if password.size > 256
      end
    end
  end
end
