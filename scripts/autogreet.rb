# autogreet.rb — greet people who join the channels you choose.
#
# Settings (Script Manager → autogreet): channels, greeting, delay.

Zchat.register(name: "Auto Greet", version: "1.1", author: "zchat",
               description: "Greets people who join selected channels")

cfg = Zchat.config
cfg.declare(:channels, "#zchat", "Channels to greet in (space separated)")
cfg.declare(:greeting, "Welcome to %{channel}, %{who}!", "Message; %{who} and %{channel} are filled in")
cfg.declare(:delay, 2, "Seconds to wait before greeting")

recent = {} # "net/nick" => time, so rejoin storms don't spam

Zchat.on(:join) do |ev|
  channels = cfg[:channels].split.map(&:downcase)
  next unless channels.include?(ev[:channel].downcase)
  next if ev[:who].casecmp?(Zchat.nick.to_s) # don't greet ourselves

  key = "#{ev[:network]}/#{ev[:who].downcase}"
  next if recent[key] && Time.now - recent[key] < 600
  recent[key] = Time.now

  text = format(cfg[:greeting], who: ev[:who], channel: ev[:channel])
  channel = ev[:channel]
  network = ev[:network]
  Zchat.after(cfg[:delay].to_f) do
    # Timers run in the context of the focused buffer: target explicitly.
    Zchat.exec("/msg #{channel} #{text}", buffer: channel, network: network)
  end
  nil # don't eat the event; zchat still shows the join
end
