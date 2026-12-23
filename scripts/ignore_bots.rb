# ignore_bots.rb — hide messages from bots, optionally into a "bots" buffer.

Zchat.register(name: "Bot Filter", version: "1.1", author: "zchat",
               description: "Hides messages from a list of bot nicks")

cfg = Zchat.config
cfg.declare(:nicks, "ChanServ NickServ MemoServ", "Nicks to hide (space separated)")
cfg.declare(:collect, true, "Show hidden messages in a \"bots\" buffer instead of dropping them")

Zchat.on(:privmsg) do |ev|
  bots = cfg[:nicks].split.map(&:downcase)
  next unless bots.include?(ev[:from].to_s.downcase)

  if cfg[:collect]
    Zchat.buffer("bots").print("#{ev[:network]} #{ev[:target]} <#{ev[:from]}> #{ev[:text]}")
  end
  :eat
end
