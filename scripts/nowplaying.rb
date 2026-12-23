# nowplaying.rb — /np announces the playing track (playerctl); ${script:np}
# shows it in the status bar.

Zchat.register(name: "Now Playing", version: "2.0", author: "zchat",
               description: "/np and a status bar item via playerctl (MPRIS)")

cfg = Zchat.config
cfg.declare(:format, "{{artist}} - {{title}}", "playerctl --format template")
cfg.declare(:announce, "is listening to %s", "Action text; %s is the track")
cfg.declare(:status_bar, true, "Keep ${script:np} updated (add it to the status bar format)")

track = ""

# Calls done with the track text, "" when nothing plays, nil without playerctl.
fetch = lambda do |done|
  Zchat.spawn("playerctl", "metadata", "--format", cfg[:format]) do |out, status|
    done.call(status.success? ? out.strip : "")
  end
rescue Zchat::Error
  done.call(nil)
end

Zchat.command("np", "/np — announce the track playing in your media player") do |_args, ctx|
  target = ctx[:buffer]
  fetch.call(lambda do |text|
    if text.nil?
      Zchat.print("[np] playerctl is not installed")
    elsif text.empty?
      Zchat.print("[np] nothing is playing")
    else
      Zchat.action(format(cfg[:announce], text), to: target)
    end
  end)
end

Zchat.status_item(:np) { track.empty? ? "" : "♪ #{track}" }

Zchat.every(5000) do
  next unless cfg[:status_bar]
  fetch.call(lambda do |text|
    text = text.to_s
    if text != track
      track = text
      Zchat.refresh_status
    end
  end)
end
