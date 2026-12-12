require "test_helper"

class Turbo::BroadcastableTestHelperInstallationTest < ActiveSupport::TestCase
  test "the test adapter has an isolated buffer from the first test" do
    run_in_test_app "test", <<~'RUBY'
      require "active_support/test_case"

      test_case = Class.new(ActiveSupport::TestCase) do
        def verify_broadcast
          assert_instance_of ActionCable::SubscriptionAdapter::Test, ActionCable.server.pubsub
          assert_empty ActionCable.server.pubsub.broadcasts("messages")
          assert_turbo_stream_broadcasts "messages", count: 1 do
            Turbo::StreamsChannel.broadcast_remove_to "messages", target: "message"
          end
        end
      end

      2.times do
        result = test_case.new("verify_broadcast").run
        abort result.failures.map(&:message).join("\n") unless result.passed?
      end
    RUBY
  end

  test "the configured adapter delivers broadcasts unless a test explicitly includes the helper" do
    run_in_test_app "inline", <<~'RUBY'
      require "active_support/test_case"

      adapter = ActionCable.server.pubsub
      deliveries = []
      adapter.subscribe("messages", deliveries.method(:push))

      test_case = Class.new(ActiveSupport::TestCase) do
        define_method(:verify_broadcast) do
          assert_same adapter, ActionCable.server.pubsub
          ActionCable.server.broadcast "messages", "real delivery"
        end
      end

      isolated_test_case = Class.new(ActiveSupport::TestCase) do
        include Turbo::Broadcastable::TestHelper

        def verify_broadcast
          assert_instance_of ActionCable::SubscriptionAdapter::Test, ActionCable.server.pubsub
          assert_turbo_stream_broadcasts "messages", count: 1 do
            Turbo::StreamsChannel.broadcast_remove_to "messages", target: "message"
          end
        end
      end

      [test_case, isolated_test_case, test_case].each do |test_case_class|
        result = test_case_class.new("verify_broadcast").run
        abort result.failures.map(&:message).join("\n") unless result.passed?
      end

      deliveries = deliveries.map { |payload| ActiveSupport::JSON.decode(payload) }
      abort "unexpected deliveries: #{deliveries.inspect}" unless deliveries == [ "real delivery", "real delivery" ]
    RUBY
  end

  private
    def run_in_test_app(adapter, check)
      environment = {
        "RAILS_ENV" => "test",
        "BUNDLE_GEMFILE" => File.expand_path("../../Gemfile", __dir__),
        "TURBO_TEST_CABLE_ADAPTER" => adapter
      }
      runner = File.expand_path("../dummy/bin/rails", __dir__)

      succeeded = nil
      output, errors = capture_subprocess_io do
        succeeded = system(environment, RbConfig.ruby, runner, "runner", check)
      end

      assert succeeded, output + errors
    end
end
