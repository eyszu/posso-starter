require "ecr"
require "html"

module Starter
  module Views
    # Rendered in the browser when someone opens their verification link.
    # Template: views/verify.ecr (compiled into the binary).
    class VerifyPage
      def initialize(@app_name : String, @ok : Bool, @heading : String, @message : String)
      end

      ECR.def_to_s "#{__DIR__}/../../views/verify.ecr"
    end
  end
end
