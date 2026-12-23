# autoreplace.rb — rewrite what you type before it is sent: fix typos,
# expand :shrug: and friends. Demonstrates the :input modifier.

Zchat.register(name: "Auto Replace", version: "1.0", author: "zchat",
               description: "Replace words in your outgoing messages")

cfg = Zchat.config
cfg.declare(:pairs, "teh=the recieve=receive :shrug:=¯\\_(ツ)_/¯ :tableflip:=(╯°□°)╯︵ ┻━┻",
            "Replacements as from=to, space separated")
cfg.declare(:in_commands, false, "Also replace inside /commands")

pairs = -> { cfg[:pairs].split.filter_map { |p| p.split("=", 2) if p.include?("=") } }

Zchat.on_input do |text, _info|
  next text if text.start_with?("/") && !cfg[:in_commands]
  pairs.call.reduce(text) do |acc, (from, to)|
    acc.gsub(/(?<![[:alnum:]])#{Regexp.escape(from)}(?![[:alnum:]])/) { to }
  end
end

Zchat.command("replace", "/replace from=to — add a replacement (no args: list)") do |args, _ctx|
  if args.include?("=")
    cfg[:pairs] = "#{cfg[:pairs]} #{args.strip}".strip
    Zchat.print("[autoreplace] added #{args.strip}")
  else
    pairs.call.each { |from, to| Zchat.print("  #{from} → #{to}") }
  end
end
