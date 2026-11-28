require "db"

module Starter
  # A small SQL-file migrator (no ORM, no extra shard).
  #
  # Files live in `db/migrations/NNNN_name.sql`:
  #
  #   -- +up
  #   CREATE TABLE things (...);
  #
  #   -- +down
  #   DROP TABLE things;
  #
  # Statements end with `;` at the end of a line. For bodies that contain
  # semicolons (functions, DO blocks) wrap the statement in `-- +begin` / `-- +end`.
  # Each migration runs in its own transaction (PostgreSQL has transactional DDL).
  class Migrator
    record Migration, version : String, name : String, up : Array(String), down : Array(String)

    class Error < Exception
    end

    FILENAME = /\A(\d+)_([A-Za-z0-9_]+)\.sql\z/

    def initialize(@db : DB::Database, @dir : String = "db/migrations")
    end

    def self.parse(text : String) : {Array(String), Array(String)}
      parser = Parser.new
      text.each_line { |line| parser.feed(line) }
      parser.finish
      {parser.up, parser.down}
    end

    def migrations : Array(Migration)
      raise Error.new("Migrations directory not found: #{@dir}") unless Dir.exists?(@dir)
      list = Dir.glob(File.join(@dir, "*.sql")).sort.map do |path|
        base = File.basename(path)
        match = FILENAME.match(base) || raise Error.new("Bad migration filename #{base.inspect} (expected 0001_name.sql)")
        up, down = self.class.parse(File.read(path))
        raise Error.new("#{base} has no `-- +up` statements") if up.empty?
        Migration.new(match[1], match[2], up, down)
      end
      dupes = list.group_by(&.version).select { |_, v| v.size > 1 }.keys
      raise Error.new("Duplicate migration version(s): #{dupes.join(", ")}") unless dupes.empty?
      list
    end

    def applied : Array(String)
      ensure_table
      @db.query_all("SELECT version FROM schema_migrations ORDER BY version", as: String)
    end

    def pending : Array(Migration)
      done = applied
      migrations.reject { |m| done.includes?(m.version) }
    end

    # Applies every pending migration. Returns the ones applied.
    def up : Array(Migration)
      todo = pending
      todo.each do |migration|
        run(migration.up) { |cn| cn.exec("INSERT INTO schema_migrations (version) VALUES ($1)", migration.version) }
      end
      todo
    end

    # Rolls back the most recently applied migration. Returns it, or nil if none.
    def down : Migration?
      last = applied.last?
      return nil unless last
      migration = migrations.find { |m| m.version == last } ||
                  raise Error.new("Applied migration #{last} has no file in #{@dir}")
      raise Error.new("#{migration.version}_#{migration.name} has no `-- +down` section") if migration.down.empty?
      run(migration.down) { |cn| cn.exec("DELETE FROM schema_migrations WHERE version = $1", migration.version) }
      migration
    end

    # {migration, applied?}
    def status : Array({Migration, Bool})
      done = applied
      migrations.map { |m| {m, done.includes?(m.version)} }
    end

    def self.create(dir : String, name : String) : String
      slug = name.strip.downcase.gsub(/[^a-z0-9]+/, "_").strip('_')
      raise Error.new("Give the migration a name, e.g. `new add_comments`") if slug.empty?
      Dir.mkdir_p(dir)
      last = Dir.glob(File.join(dir, "*.sql")).compact_map { |p| File.basename(p).split('_', 2).first.to_i? }.max? || 0
      path = File.join(dir, "#{(last + 1).to_s.rjust(4, '0')}_#{slug}.sql")
      File.write(path, "-- +up\n\n\n-- +down\n\n")
      path
    end

    private def ensure_table : Nil
      @db.exec <<-SQL
        CREATE TABLE IF NOT EXISTS schema_migrations (
          version    TEXT        PRIMARY KEY,
          applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
        )
        SQL
    end

    private def run(statements : Array(String), &block : DB::Connection ->) : Nil
      ensure_table
      @db.transaction do |tx|
        cn = tx.connection
        statements.each { |sql| cn.exec(sql) }
        block.call(cn)
      end
    end

    # Splits a migration file into its `up` and `down` statement lists.
    class Parser
      getter up = [] of String
      getter down = [] of String
      @section : Array(String)? = nil
      @lines = [] of String
      @block = false

      def feed(line : String) : Nil
        marker = line.strip
        case marker
        when "-- +up"
          flush
          @section = @up
        when "-- +down"
          flush
          @section = @down
        when "-- +begin"
          @block = true
        when "-- +end"
          @block = false
          flush
        else
          return if @section.nil?
          @lines << line
          flush if !@block && marker.ends_with?(';') && !marker.starts_with?("--")
        end
      end

      def finish : Nil
        flush
      end

      private def flush : Nil
        statement = @lines.join('\n').strip
        @lines.clear
        return if statement.empty?
        return if statement.lines.all? { |l| l.strip.empty? || l.strip.starts_with?("--") }
        @section.try(&.<<(statement))
      end
    end
  end
end
