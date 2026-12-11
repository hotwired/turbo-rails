class InlineStreamsController < ApplicationController
  def show
    stream = turbo_stream.append(:messages, "message_1")

    case params[:layout]
    when "default"
      render turbo_stream: stream, layout: true
    when "named"
      render turbo_stream: [ stream, String.new(turbo_stream.remove("stale-message")) ],
        layout: "inline_streams", formats: [ :html ],
        locals: { layout_message: "Named layout" }, assigns: { layout_suffix: " from assigns" }
    when "disabled"
      render turbo_stream: stream, layout: false
    when "template"
      render turbo_stream: false, layout: true
    else
      render turbo_stream: stream
    end
  end
end
