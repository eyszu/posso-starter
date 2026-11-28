require "./spec_helper"

describe Starter::Dotenv do
  it "parses values, quotes, exports and comments" do
    env = Starter::Dotenv.parse(<<-ENV)
      # comment
      PLAIN=value
      export EXPORTED=yes
      SPACED = padded
      DQ="hello # not a comment"
      SQ='raw $value'
      INLINE=kept # dropped
      URL=postgres://u:p@h/db?x=1#frag
      ESC="line1\\nline2"
      =novalue
      BAD KEY=x
      ENV
    env["PLAIN"].should eq "value"
    env["EXPORTED"].should eq "yes"
    env["SPACED"].should eq "padded"
    env["DQ"].should eq "hello # not a comment"
    env["SQ"].should eq "raw $value"
    env["INLINE"].should eq "kept"
    env["URL"].should eq "postgres://u:p@h/db?x=1#frag"
    env["ESC"].should eq "line1\nline2"
    env.has_key?("BAD KEY").should be_false
  end

  it "does not override real environment variables" do
    path = File.tempname("dotenv", ".env")
    File.write(path, "STARTER_SPEC_A=from_file\nSTARTER_SPEC_B=from_file\n")
    ENV["STARTER_SPEC_A"] = "from_env"
    ENV.delete("STARTER_SPEC_B")
    begin
      Starter::Dotenv.load(path)
      ENV["STARTER_SPEC_A"].should eq "from_env"
      ENV["STARTER_SPEC_B"].should eq "from_file"
    ensure
      File.delete?(path)
      ENV.delete("STARTER_SPEC_A")
      ENV.delete("STARTER_SPEC_B")
    end
  end
end

describe Starter::Security do
  it "hashes and verifies passwords" do
    stored = Starter::Security.hash_password("correct horse", 1_000)
    stored.should start_with("pbkdf2-sha256$1000$")
    Starter::Security.verify_password("correct horse", stored).should be_true
    Starter::Security.verify_password("wrong", stored).should be_false
  end

  it "salts every hash" do
    Starter::Security.hash_password("same", 1_000).should_not eq Starter::Security.hash_password("same", 1_000)
  end

  it "rejects malformed stored hashes" do
    Starter::Security.verify_password("x", "").should be_false
    Starter::Security.verify_password("x", "md5$1$aa$bb").should be_false
    Starter::Security.verify_password("x", "pbkdf2-sha256$zero$zz$zz").should be_false
  end

  it "makes unique 64-char tokens and stable digests" do
    a = Starter::Security.random_token
    a.size.should eq 64
    a.should_not eq Starter::Security.random_token
    Starter::Security.digest(a).should eq Starter::Security.digest(a)
    Starter::Security.digest(a).should_not eq a
  end
end

describe Starter::Migrator do
  it "splits up/down sections into statements" do
    up, down = Starter::Migrator.parse(<<-SQL)
      -- +up
      -- a comment
      CREATE TABLE a (id int);
      CREATE INDEX a_idx ON a (id);

      -- +begin
      CREATE FUNCTION f() RETURNS int AS $$
      BEGIN
        RETURN 1;
      END;
      $$ LANGUAGE plpgsql;
      -- +end

      -- +down
      DROP TABLE a;
      SQL
    up.size.should eq 3
    up[0].should contain "CREATE TABLE a"
    up[2].should contain "RETURN 1;"
    up[2].should contain "LANGUAGE plpgsql;"
    down.should eq ["DROP TABLE a;"]
  end

  it "ignores comment-only trailers" do
    up, _ = Starter::Migrator.parse("-- +up\nSELECT 1;\n-- trailing note\n")
    up.should eq ["SELECT 1;"]
  end

  it "creates numbered migration files" do
    dir = File.join(Dir.tempdir, "migr-#{Random::Secure.hex(4)}")
    begin
      File.basename(Starter::Migrator.create(dir, "Add Comments!")).should eq "0001_add_comments.sql"
      File.basename(Starter::Migrator.create(dir, "more")).should eq "0002_more.sql"
    ensure
      Dir.glob(File.join(dir, "*")).each { |f| File.delete(f) }
      Dir.delete(dir)
    end
  end
end

describe Starter::Uploads do
  it "detects image types by magic bytes" do
    d = ->(b : Bytes) { Starter::Uploads.detect_extension(b) }
    d.call(Bytes[0xFF, 0xD8, 0xFF, 0xE0, 0, 0]).should eq "jpg"
    d.call(Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0]).should eq "png"
    d.call("GIF89a....".to_slice).should eq "gif"
    d.call("GIF87a....".to_slice).should eq "gif"
    d.call("RIFF\0\0\0\0WEBPVP8 ".to_slice).should eq "webp"
  end

  it "rejects everything else" do
    d = ->(b : Bytes) { Starter::Uploads.detect_extension(b) }
    d.call("<?php echo 1; ?>".to_slice).should be_nil
    d.call("<svg xmlns=...>".to_slice).should be_nil
    d.call("RIFF\0\0\0\0WAVEfmt ".to_slice).should be_nil
    d.call(Bytes.empty).should be_nil
    d.call(Bytes[0xFF]).should be_nil
  end
end

describe Starter::ConsoleMailer do
  it "prints the verification link" do
    io = IO::Memory.new
    Starter::ConsoleMailer.new(io).deliver_verification("a@b.co", "http://x/verify?token=abc", "App", 24.hours)
    out = io.to_s
    out.should contain "To:      a@b.co"
    out.should contain "http://x/verify?token=abc"
    out.should contain "24 hours"
  end
end
