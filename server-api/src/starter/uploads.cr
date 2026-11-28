require "http/server"
require "random/secure"

module Starter
  # Multipart upload handling. Spectre does not parse `multipart/form-data`, so
  # this wraps Crystal's `HTTP::FormData` and adds the safety rails an upload
  # endpoint needs:
  #
  #   * size cap (checked from Content-Length up front and while streaming),
  #   * the file type is decided by its magic bytes, never by the client's
  #     filename or Content-Type,
  #   * the stored name is random, so user input never touches the filesystem path,
  #   * the upload is written to a dot-file first (never served) and only moved
  #     into place by `commit`.
  module Uploads
    # Multipart framing + text fields on top of the file size limit.
    OVERHEAD       = 64 * 1024
    MAX_FIELD_SIZE = 256 * 1024

    # Detects an image type from its first bytes. Returns the file extension.
    def self.detect_extension(head : Bytes) : String?
      if starts?(head, Bytes[0xFF, 0xD8, 0xFF])
        "jpg"
      elsif starts?(head, Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        "png"
      elsif starts?(head, "GIF87a".to_slice) || starts?(head, "GIF89a".to_slice)
        "gif"
      elsif head.size >= 12 && starts?(head, "RIFF".to_slice) && head[8, 4] == "WEBP".to_slice
        "webp"
      end
    end

    private def self.starts?(head : Bytes, prefix : Bytes) : Bool
      head.size >= prefix.size && head[0, prefix.size] == prefix
    end

    # A file received in a request. Call `commit` to keep it or `discard` to drop it.
    class Upload
      getter size : Int64
      getter extension : String
      getter filename : String?

      def initialize(@dir : String, @tmp_path : String, @size : Int64, @extension : String)
      end

      # Moves the file into the uploads directory and returns its stored name.
      def commit : String
        name = "#{Random::Secure.hex(16)}.#{@extension}"
        File.rename(@tmp_path, File.join(@dir, name))
        @filename = name
        name
      end

      # Removes the temp file, or the committed file if `commit` already ran.
      def discard : Nil
        File.delete?(@tmp_path)
        @filename.try { |name| File.delete?(File.join(@dir, name)) }
      end
    end

    # Text fields plus (at most) one uploaded file.
    class Form
      getter fields : Hash(String, String)
      getter file : Upload?

      def initialize(@fields : Hash(String, String), @file : Upload?)
      end

      def [](name : String) : String
        @fields[name]? || ""
      end
    end

    # Parses a multipart request. `file_field` is the name of the file input.
    # Raises `Spectre::HTTPError` (400/411/413/415/422) on bad input.
    def self.parse(req : Spectre::Request, dir : String, max_bytes : Int64, file_field : String = "image") : Form
      content_type = req.header("Content-Type") || ""
      unless content_type.downcase.starts_with?("multipart/form-data")
        Spectre.halt(415, "Content-Type must be multipart/form-data")
      end
      length = req.header("Content-Length").try(&.to_i64?) || Spectre.halt(411, "Content-Length is required")
      if length > max_bytes + OVERHEAD
        Spectre.halt(413, "Request too large (max upload is #{max_bytes // (1024 * 1024)} MB)")
      end

      fields = {} of String => String
      upload : Upload? = nil
      begin
        HTTP::FormData.parse(req.raw) do |part|
          if part.name == file_field
            # A browser sends an empty filename when no file was chosen.
            if part.filename.try { |n| !n.empty? }
              Spectre.halt(400, "Send only one #{file_field}") if upload
              upload = save(part.body, dir, max_bytes, file_field)
            end
          else
            text = IO::Sized.new(part.body, MAX_FIELD_SIZE.to_i64 + 1).gets_to_end
            Spectre.halt(413, "Field #{part.name.inspect} is too large") if text.bytesize > MAX_FIELD_SIZE
            fields[part.name] = text
          end
        end
      rescue ex : HTTP::FormData::Error | MIME::Multipart::Error
        upload.try(&.discard)
        Spectre.halt(400, "Malformed multipart body")
      rescue ex
        upload.try(&.discard)
        raise ex
      end
      Form.new(fields, upload)
    end

    private def self.save(io : IO, dir : String, max_bytes : Int64, field : String) : Upload
      tmp = File.join(dir, ".upload-#{Random::Secure.hex(8)}.tmp")
      size = 0_i64
      head = Bytes.new(12)
      head_size = 0
      begin
        File.open(tmp, "w", perm: 0o644) do |file|
          buffer = Bytes.new(16 * 1024)
          while (read = io.read(buffer)) > 0
            if head_size < head.size
              take = Math.min(read, head.size - head_size)
              buffer[0, take].copy_to(head[head_size, take])
              head_size += take
            end
            size += read
            Spectre.halt(413, "#{field} is too large (max #{max_bytes // (1024 * 1024)} MB)") if size > max_bytes
            file.write(buffer[0, read])
          end
        end
        Spectre.halt(422, "#{field} is empty") if size == 0
        ext = detect_extension(head[0, head_size]) ||
              Spectre.halt(422, "#{field} must be a JPEG, PNG, GIF or WebP image")
        Upload.new(dir, tmp, size, ext)
      rescue ex
        File.delete?(tmp)
        raise ex
      end
    end
  end
end
