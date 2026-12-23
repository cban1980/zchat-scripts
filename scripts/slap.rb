# slap.rb — /slap <nick> and a "Fun" right-click menu for nicks.

Zchat.register(name: "Slap", version: "1.1", author: "zchat",
               description: "The classic trout, plus a few friends")

cfg = Zchat.config
cfg.declare(:objects, "a large trout, a wet noodle, a rubber chicken, an RFC 1459 printout",
            "Things to slap with (comma separated); one is picked at random")

slap = lambda do |nick, to|
  thing = cfg[:objects].split(",").map(&:strip).reject(&:empty?).sample || "a large trout"
  Zchat.action("slaps #{nick} around a bit with #{thing}", to: to)
end

Zchat.command("slap", "/slap <nick> — slap someone with something") do |args, ctx|
  nick = args.to_s.strip
  if nick.empty?
    Zchat.print("usage: /slap <nick>")
  else
    slap.call(nick, ctx[:buffer])
  end
end

Zchat.menu(:nick, "Fun/Slap") { |m| slap.call(m[:nick], m[:channel] || m[:buffer]) }
Zchat.menu(:nick, "Fun/Hug") { |m| Zchat.action("hugs #{m[:nick]}", to: m[:channel] || m[:buffer]) }
