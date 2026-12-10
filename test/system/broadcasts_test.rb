require "application_system_test_case"

class BroadcastsTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper
  extend Turbo::Streams::StreamName

  test "Message broadcasts Turbo Streams" do
    visit messages_path

    assert_broadcasts_text "Message 1", to: :messages do |text, target|
      Message.create(content: text).broadcast_append_to(target)
    end
  end

  test "Message broadcasts with html: render option" do
    visit messages_path

    assert_broadcasts_text "Hello, with html: option", to: :messages do |text, target|
      Message.create(content: "Ignored").broadcast_append_to(target, html: text)
    end
  end

  test "Message broadcasts with renderable: render option" do
    visit messages_path

    assert_broadcasts_text "Test message", to: :messages do |text, target|
      Message.create(content: "Ignored").broadcast_append_to(target, renderable: MessageComponent.new(text))
    end
  end

  test "Does not render the layout twice when passed a component" do
    visit messages_path

    Message.create(content: "Ignored").broadcast_append_to(:messages, renderable: MessageComponent.new("test"))

    assert_selector("title", count: 1, visible: false, text: "Dummy")
  end

  test "Message broadcasts with extra attributes to turbo stream tag" do
    visit messages_path

    assert_broadcasts_text "Message 1", to: :messages do |text, target|
      Message.create(content: text).broadcast_action_to(target, action: :append, attributes: { "data-foo": "bar" })
    end
  end

  test "Message broadcasts with correct extra attributes to turbo stream tag" do
    visit messages_path

    assert_forwards_turbo_stream_tag_attribute attr_key: "data-foo", attr_value: "bar", to: :messages do |attr_key, attr_value, target|
      Message.create(content: text).broadcast_action_to(target, action: :test, attributes: { attr_key => attr_value })
    end
  end

  test "Message broadcasts with no rendering" do
    visit messages_path

    assert_forwards_turbo_stream_tag_attribute attr_key: "data-foo", attr_value: "bar", to: :messages do |attr_key, attr_value, target|
      Message.create(content: text).broadcast_action_to(target, action: :test, render: false, partial: "non_existant", attributes: { attr_key => attr_value })
    end
  end

  test "Message broadcasts later with extra attributes to turbo stream tag" do
    visit messages_path

    perform_enqueued_jobs do
      assert_broadcasts_text "Message 1", to: :messages do |text, target|
        Message.create(content: text).broadcast_action_later_to(target, action: :append, attributes: { "data-foo": "bar" })
      end
    end
  end


  test "Message broadcasts later with correct extra attributes to turbo stream tag" do
    visit messages_path

    perform_enqueued_jobs do
      assert_forwards_turbo_stream_tag_attribute attr_key: "data-foo", attr_value: "bar", to: :messages do |attr_key, attr_value, target|
        Message.create(content: text).broadcast_action_later_to(target, action: :test, attributes: { attr_key => attr_value })
      end
    end
  end

  test "Message broadcasts later with no rendering" do
    visit messages_path

    perform_enqueued_jobs do
      assert_forwards_turbo_stream_tag_attribute attr_key: "data-foo", attr_value: "bar", to: :messages do |attr_key, attr_value, target|
        Message.create(content: text).broadcast_action_to(target, action: :test, render: false, partial: "non_existant", attributes: { attr_key => attr_value })
      end
    end
  end

  test "Users::Profile broadcasts Turbo Streams" do
    visit users_profiles_path

    assert_broadcasts_text "Profile 1", to: :users_profiles do |text, target|
      Users::Profile.new(id: 1, name: text).broadcast_append_to(target)
    end
  end

  test "passing extra parameters to channel" do
    visit section_messages_path

    assert_broadcasts_text "In a section", to: :messages do |text|
      Message.create(content: text).broadcast_append_to(:important_messages)
    end
  end

  test "the turbo-cable-stream-source observes attribute changes" do
    original, broadcasted = Message.create! [{ content: "original content" }, { content: "broadcasted content" }]

    visit message_path(original)
    reconnect_cable_stream_source from: original, to: broadcasted

    assert_text original.content
    assert_broadcasts_text broadcasted.content, to: dom_id(original) do
      broadcasted.broadcast_update target: dom_id(original)
    end
    assert_no_text original.content
  end

  test "the turbo-cable-stream-source stays connected through a morph refresh" do
    message = Message.create!(content: "original content")

    visit message_path(message)
    assert_turbo_cable_stream_source message, connected: true

    message.update!(content: "refreshed content")
    message.broadcast_refresh

    assert_text message.content
    assert_turbo_cable_stream_source message, connected: true
  end

  test "a turbo-cable-stream-source connects when an identical one is already connected" do
    visit messages_path
    assert_turbo_cable_stream_source "messages", connected: true

    original = find(:turbo_cable_stream_source, "messages")
    original.execute_script <<~JS
      const duplicate = this.cloneNode()
      duplicate.removeAttribute("connected")
      duplicate.id = "duplicate"
      this.after(duplicate)
    JS
    connect_turbo_cable_stream_sources

    assert_turbo_cable_stream_source "messages", connected: true, count: 2
    original.execute_script "this.remove()"
    find(:turbo_cable_stream_source, "messages", id: "duplicate").execute_script <<~JS
      const another = this.cloneNode()
      another.removeAttribute("connected")
      another.id = "another"
      this.after(another)
    JS

    assert_turbo_cable_stream_source "messages", id: "duplicate", connected: true
    assert_turbo_cable_stream_source "messages", id: "another", connected: true
    assert_broadcasts_text "Message 1", to: :messages do |text, target|
      Message.create(content: text).broadcast_append_to(target)
    end
  end

  test "a turbo-cable-stream-source connects when an identical one was removed before subscribing" do
    visit messages_path
    assert_turbo_cable_stream_source "messages", connected: true

    original = find(:turbo_cable_stream_source, "messages")
    original.execute_script <<~JS
      const removed = this.cloneNode()
      removed.removeAttribute("connected")
      this.after(removed)
      removed.remove()
    JS
    assert_equal 2, original.evaluate_script(<<~JS)
      this.subscription.consumer.subscriptions.findAll(this.subscription.identifier).length
    JS
    original.execute_script <<~JS
      const later = this.cloneNode()
      later.removeAttribute("connected")
      later.id = "later"
      this.remove()
      document.body.append(later)
    JS

    assert_turbo_cable_stream_source "messages", id: "later", connected: true
  end

  test "a turbo-cable-stream-source ignores a stale connected attribute on an identical one" do
    visit messages_path

    find(:turbo_cable_stream_source, "messages").execute_script <<~JS
      const stale = this.cloneNode()
      stale.setAttribute("signed-stream-name", "rejected")
      const duplicate = stale.cloneNode()
      duplicate.removeAttribute("connected")
      this.after(stale, duplicate)
    JS

    assert_turbo_cable_stream_source "rejected", connected: true, count: 1
    assert_turbo_cable_stream_source "rejected", connected: false, count: 1
  end

  private

  def reconnect_cable_stream_source(from:, to:)
    cable_stream_source = find(:turbo_cable_stream_source, signed_stream_name: from)

    cable_stream_source.execute_script <<~JS, signed_stream_name(to)
      this.setAttribute("signed-stream-name", arguments[0])
    JS
  end

  def assert_broadcasts_text(text, to:, &block)
    within(:element, id: to) { assert_no_text text }

    [text, to].yield_self(&block)

    within(:element, id: to) { assert_text text }
  end

  def assert_forwards_turbo_stream_tag_attribute(attr_key:, attr_value:, to:, &block)
    execute_script(<<~SCRIPT)
      Turbo.StreamActions.test = function () {
        const attribute = this.getAttribute('#{attr_key}')

        document.getElementById('#{to}').innerHTML = attribute
      }
    SCRIPT

    within(:element, id: to) { assert_no_text attr_value }

    [attr_key, attr_value, to].yield_self(&block)

    within(:element, id: to) { assert_text attr_value }
  end
end
