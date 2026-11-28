module Starter
  # Swap `ConsoleMailer` for an SMTP / API-backed subclass in production;
  # nothing else in the app needs to change.
  abstract class Mailer
    abstract def deliver(to : String, subject : String, body : String) : Nil

    def deliver_verification(to : String, link : String, app_name : String, valid_for : Time::Span) : Nil
      deliver(
        to,
        "Verify your email for #{app_name}",
        <<-TEXT
        Welcome to #{app_name}!

        Confirm your email address by opening this link in your browser:

          #{link}

        The link expires in #{valid_for.total_hours.to_i} hours. If you did not sign up, ignore this message.
        TEXT
      )
    end
  end

  # "Sends" mail by printing it to the console. Handy in development.
  class ConsoleMailer < Mailer
    def initialize(@io : IO = STDOUT)
    end

    def deliver(to : String, subject : String, body : String) : Nil
      @io.puts
      @io.puts "================= EMAIL (console mailer) ================="
      @io.puts "To:      #{to}"
      @io.puts "Subject: #{subject}"
      @io.puts "----------------------------------------------------------"
      @io.puts body
      @io.puts "=========================================================="
      @io.puts
      @io.flush
    end
  end
end
