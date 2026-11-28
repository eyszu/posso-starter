require "../config"
require "../repos"
require "../uploads"
require "../auth"

module Starter
  module Routes
    # Blog posts with an optional image.
    class Posts
      MAX_TITLE =    200
      MAX_BODY  = 50_000

      def initialize(@config : Config, @sessions : Repos::Sessions, @posts : Repos::Posts)
      end

      def router : Spectre::Router
        router = Spectre::Router.new
        auth = Auth.require_user(@sessions)

        # POST /api/posts   multipart/form-data: title, body, image (optional file)
        router.post "/api/posts", auth do |req, res|
          user = req.current_user || Spectre.halt(401, "Authentication required")
          form = Uploads.parse(req, @config.upload_dir, @config.max_upload_bytes, "image")

          begin
            title = form["title"].strip
            body = form["body"].strip
            Spectre.halt(422, "title is required") if title.empty?
            Spectre.halt(422, "title must be at most #{MAX_TITLE} characters") if title.size > MAX_TITLE
            Spectre.halt(422, "body is required") if body.empty?
            Spectre.halt(422, "body must be at most #{MAX_BODY} characters") if body.size > MAX_BODY

            image = form.file.try(&.commit)
            post = @posts.create(user.id, title, body, image)
          rescue ex
            form.file.try(&.discard) # also removes a committed file if the insert failed
            raise ex
          end

          res.status(201).header("Location", "/api/posts/#{post.id}").json(post)
        end

        # GET /api/posts?limit=20&before=<id>
        router.get "/api/posts" do |req, res|
          limit = (req.query["limit"]? || "20").to_i? || Spectre.halt(400, "limit must be an integer")
          limit = limit.clamp(1, 100)
          before = req.query["before"]?.try { |v| v.to_i64? || Spectre.halt(400, "before must be an integer") }

          posts = @posts.list(limit, before)
          next_before = posts.size == limit ? posts.last.id : nil
          res.json({posts: posts, next_before: next_before})
        end

        # GET /api/posts/:id
        router.get "/api/posts/:id" do |req, res|
          post = @posts.find(req.params.int("id")) || Spectre.halt(404, "Post not found")
          res.json(post)
        end

        router
      end
    end
  end
end
