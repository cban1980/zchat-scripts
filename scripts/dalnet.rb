# dalnet.rb — DALnet services: NickServ, ChanServ and MemoServ in one place.
#
# Identifying to NickServ is built into zchat (and the bouncer, so it keeps
# working while zchat is closed): set the password in the network's settings,
# /dalnet password, or right-click the network → DALnet → NickServ password….
# zchat then identifies after connecting and whenever NickServ asks, and takes
# your nick back with GHOST / RELEASE.
#
# This script adds the rest (settings: /dalnet settings):
# - identifies to ChanServ as founder of your channels, asks for ops on join,
#   and gets you UNBANned / INVITEd and rejoins when a channel keeps you out;
# - tells you about new memos;
# - collects the services' replies in a "dalnet" buffer, where you can type
#   "ns …", "cs …" or "ms …" (or use /ns, /cs, /ms anywhere);
# - menus for the common commands, and ${script:dalnet} for the status bar.
#
# Everything goes to NickServ@services.dal.net etc., the full addresses, so a
# password can't reach an impostor using a look-alike nick.

Zchat.register(name: "DALnet Services", version: "1.0", author: "zchat",
               description: "NickServ, ChanServ and MemoServ on DALnet: founder identify, ops, unban, memos")

ME = Zchat.script_name # this script's name, for its settings page

SERVICES = {
  "nickserv" => "NickServ@services.dal.net",
  "chanserv" => "ChanServ@services.dal.net",
  "memoserv" => "MemoServ@services.dal.net"
}.freeze
SHORT = { "ns" => "nickserv", "cs" => "chanserv", "ms" => "memoserv" }.freeze
NAMES = { "nickserv" => "NickServ", "chanserv" => "ChanServ", "memoserv" => "MemoServ" }.freeze

cfg = Zchat.config
cfg.declare(:networks, "DALnet", "Networks to act on (space separated); servers under dal.net always count")
cfg.declare(:channel_passwords, "", "Founder passwords: #channel=password, space separated", type: :password)
cfg.declare(:op_channels, "", "Ask ChanServ for ops when you join these channels (space separated, * = all)")
cfg.declare(:unban_rejoin, true, "When banned or invite-only, ask ChanServ to UNBAN / INVITE you and rejoin")
cfg.declare(:join_on_invite, true, "Join channels ChanServ invites you to")
cfg.declare(:memo_notify, true, "Desktop notification for new memos")
cfg.declare(:services_buffer, true, "Show services' replies in the \"dalnet\" buffer instead of the status buffer")

# Per network (by name): what we know about it.
State = Struct.new(:dal, :identified, :pending_join, keyword_init: true)
nets = Hash.new { |h, k| h[k] = State.new(dal: false, identified: false, pending_join: {}) }

dal = lambda do |network|
  return false if network.to_s.empty?
  nets[network].dal || cfg[:networks].to_s.split.any? { |n| n.casecmp?(network) }
end

my_nick = ->(network) { Zchat.me(network: network)[:nick].to_s rescue Zchat.nick.to_s }

# The DALnet network to use outside an event: the context network if it is
# DALnet, else the first connected one.
pick = lambda do
  return Zchat.network if dal.call(Zchat.network)
  n = Zchat.networks.find { |x| x[:connected] && dal.call(x[:name]) }
  n && n[:name]
end

out = nil # the "dalnet" buffer, created below

# Hide secrets in what we echo.
mask = lambda do |text|
  cmd, a, b = text.strip.split(/\s+/, 3)
  case cmd.to_s.downcase
  when "identify", "ghost", "recover", "release"
    # IDENTIFY [nick|#channel] password, GHOST nick [password]
    if b then "#{cmd} #{a} ****"
    elsif cmd.casecmp?("identify") && a then "#{cmd} ****"
    else text
    end
  when "register", "drop", "sendpass", "sendauth"
    a.to_s.start_with?("#") ? "#{cmd} #{a} ****" : "#{cmd} ****"
  when "set"
    text =~ /passw(or)?d/i ? text.sub(/(passw(?:or)?d)\b.*/i, '\1 ****') : text
  when "forward"
    b ? "#{cmd} #{a} ****" : text
  else text
  end
end

tell = lambda do |network, service, text|
  Zchat.raw("PRIVMSG #{SERVICES.fetch(service)} :#{text}", network: network)
  out.print("\x0314→ #{NAMES[service]}\x0F #{mask.call(text)}  \x0314(#{network})\x0F")
end

out = Zchat.buffer("dalnet") do |line, buf|
  word, rest = line.strip.split(/\s+/, 2)
  service = SHORT[word.to_s.downcase] || (SERVICES.key?(word.to_s.downcase) ? word.downcase : nil)
  if service && rest
    network = pick.call
    if network
      tell.call(network, service, rest)
    else
      buf.print("Not connected to DALnet.")
    end
  else
    buf.print("Type ns, cs or ms and a command, e.g. \"ns info #{Zchat.nick}\" or \"cs info #channel\". /dalnet help lists the rest.")
  end
end

note = ->(text) { out.print("\x0310•\x0F #{text}") }

chan_passwords = lambda do
  cfg[:channel_passwords].to_s.split.filter_map do |pair|
    c, p = pair.split("=", 2)
    [c.downcase, p] if c&.start_with?("#") && p && !p.empty?
  end.to_h
end

op_wanted = lambda do |channel|
  list = cfg[:op_channels].to_s.split.map(&:downcase)
  list.include?("*") || list.include?(channel.downcase)
end

# The network's own settings, where the NickServ password lives.
network_settings = ->(network) { Zchat.exec("/editnet #{network}") }

# ---- events -----------------------------------------------------------------

Zchat.on(:connected) do |ev|
  nets[ev[:network]].dal = ev[:server].to_s.downcase.end_with?("dal.net")
  nil
end

Zchat.on(:registered) do |ev|
  st = nets[ev[:network]]
  st.dal ||= ev[:server].to_s.downcase.end_with?("dal.net")
  st.identified = false
  nil
end

Zchat.on(:disconnected) do |ev|
  nets[ev[:network]].identified = false
  Zchat.refresh_status
  nil
end

Zchat.on(:nick) do |ev|
  network = ev[:network]
  me = my_nick.call(network)
  if dal.call(network) && (ev[:old].casecmp?(me) || ev[:new].casecmp?(me))
    nets[network].identified = false
    Zchat.refresh_status
  end
  nil
end

Zchat.on(:notice) do |ev|
  network = ev[:network]
  service = ev[:from].to_s.downcase
  next unless dal.call(network) && SERVICES.key?(service)
  text = ev[:text].to_s
  plain = text.gsub(/[\x02\x0F\x16\x1D\x1F]|\x03\d{0,2}(,\d{1,2})?/, "")

  case service
  when "nickserv"
    if plain =~ /password accepted|you are now (identified|recognized)|you have identified/i
      nets[network].identified = true
      # Founder identify once NickServ knows us.
      chan_passwords.call.each { |c, p| tell.call(network, "chanserv", "IDENTIFY #{c} #{p}") }
      Zchat.refresh_status
    elsif plain =~ /(incorrect|invalid|wrong)\s+password|password\s+(is\s+)?(incorrect|invalid)/i
      nets[network].identified = false
      Zchat.notify("DALnet: NickServ password refused", "Check it with /dalnet password")
      Zchat.refresh_status
    end
  when "memoserv"
    if (m = plain.match(/you have (\d+) new memos?/i)) && cfg[:memo_notify]
      Zchat.notify("DALnet: #{m[1]} new memo#{m[1] == '1' ? '' : 's'}", "Type \"ms read new\" in the dalnet buffer")
    end
  end

  if cfg[:services_buffer]
    out.print("\x02#{ev[:from]}\x02 #{text}  \x0314(#{network})\x0F")
    next :eat
  end
  nil
end

Zchat.on(:join) do |ev|
  network = ev[:network]
  next unless dal.call(network) && ev[:who].casecmp?(my_nick.call(network))
  nets[network].pending_join.delete(ev[:channel].downcase)
  tell.call(network, "chanserv", "OP #{ev[:channel]} #{ev[:who]}") if op_wanted.call(ev[:channel])
  nil
end

Zchat.on(:numeric) do |ev|
  network = ev[:network]
  next unless dal.call(network) && cfg[:unban_rejoin]
  channel = ev[:text].to_s.split.first.to_s
  next unless channel.start_with?("#")
  st = nets[network]
  tries = st.pending_join[channel.downcase].to_i
  next if tries >= 2 # ChanServ couldn't help: don't loop
  case ev[:code]
  when "474" # banned
    st.pending_join[channel.downcase] = tries + 1
    tell.call(network, "chanserv", "UNBAN #{channel} #{my_nick.call(network)}")
    Zchat.after(3) { Zchat.raw("JOIN #{channel}", network: network) }
  when "473" # invite only: the invite arrives as an :invite event
    st.pending_join[channel.downcase] = tries + 1
    tell.call(network, "chanserv", "INVITE #{channel}")
  end
  nil
end

Zchat.on(:invite) do |ev|
  next unless dal.call(ev[:network]) && ev[:from].to_s.casecmp?("ChanServ") && cfg[:join_on_invite]
  Zchat.raw("JOIN #{ev[:channel]}", network: ev[:network])
  nil
end

# ---- commands ---------------------------------------------------------------

SERVICES.each_key do |service|
  short = SHORT.key(service)
  Zchat.command(short, "/#{short} <command> — #{NAMES[service]} on DALnet (e.g. /#{short} help)") do |args, _ctx|
    network = pick.call
    if network.nil?
      Zchat.print("Not connected to DALnet.")
    else
      tell.call(network, service, args.to_s.strip.empty? ? "HELP" : args.strip)
      out.show if args.to_s.strip.empty?
    end
  end
end

HELP = <<~TEXT.freeze
  /dalnet status           what the script knows per network
  /dalnet password         set the NickServ password (the network's settings)
  /dalnet memos            list your memos
  /dalnet settings         this script's settings (ChanServ, memos, buffer)
  /ns, /cs, /ms <command>  talk to NickServ, ChanServ, MemoServ (or type ns/cs/ms in the dalnet buffer)
TEXT

Zchat.command("dalnet", "/dalnet [status|password|memos|settings|help] — DALnet services") do |args, _ctx|
  sub = args.to_s.strip.downcase
  network = pick.call
  case sub
  when "settings", "config", "prefs"
    next Zchat.open_settings(ME)
  when "password", "nickserv", "identify"
    name = network || Zchat.networks.map { |n| n[:name] }.find { |n| dal.call(n) }
    next name ? network_settings.call(name) : note.call("No DALnet network: add it under Preferences → Networks → Presets.")
  when "memos"
    network ? tell.call(network, "memoserv", "LIST") : note.call("Not connected to DALnet.")
  when "", "status"
    found = Zchat.networks.select { |n| dal.call(n[:name]) }
    note.call("No DALnet network: add one (Preferences → Networks → Presets) or name yours in /dalnet settings.") if found.empty?
    found.each do |n|
      st = nets[n[:name]]
      state = if !n[:connected] then "not connected"
              elsif st.identified then "identified as #{n[:nick]}"
              else "connected as #{n[:nick]}, not identified (NickServ password: /dalnet password)"
              end
      note.call("#{n[:name]}: #{state}")
    end
  else
    HELP.each_line { |l| note.call(l.chomp) }
  end
  out.show
end

# ---- menus ------------------------------------------------------------------

on_dal = lambda do |m, &blk|
  network = m[:network]
  if dal.call(network)
    blk.call(network)
  else
    Zchat.print("#{network} is not DALnet (see /dalnet settings).")
  end
end

Zchat.menu(:nick, "DALnet/NickServ info") { |m| on_dal.call(m) { |n| tell.call(n, "nickserv", "INFO #{m[:nick]}") } }
Zchat.menu(:nick, "DALnet/Identified? (ACC)") { |m| on_dal.call(m) { |n| tell.call(n, "nickserv", "ACC #{m[:nick]}") } }
Zchat.menu(:nick, "DALnet/Access level here") do |m|
  on_dal.call(m) { |n| tell.call(n, "chanserv", "ACCESS #{m[:channel]} #{m[:nick]}") if m[:channel] }
end
Zchat.menu(:channel, "DALnet/ChanServ info") { |m| on_dal.call(m) { |n| tell.call(n, "chanserv", "INFO #{m[:channel]}") } }
Zchat.menu(:channel, "DALnet/Op me") { |m| on_dal.call(m) { |n| tell.call(n, "chanserv", "OP #{m[:channel]} #{my_nick.call(n)}") } }
Zchat.menu(:channel, "DALnet/Unban me") { |m| on_dal.call(m) { |n| tell.call(n, "chanserv", "UNBAN #{m[:channel]} #{my_nick.call(n)}") } }
Zchat.menu(:channel, "DALnet/Invite me") { |m| on_dal.call(m) { |n| tell.call(n, "chanserv", "INVITE #{m[:channel]}") } }
Zchat.menu(:channel, "DALnet/Op list (AOP)") { |m| on_dal.call(m) { |n| tell.call(n, "chanserv", "AOP #{m[:channel]} LIST") } }
Zchat.menu(:network, "DALnet/NickServ password…") { |m| network_settings.call(m[:network]) }
Zchat.menu(:network, "DALnet/List memos") { |m| on_dal.call(m) { |n| tell.call(n, "memoserv", "LIST") } }
Zchat.menu(:network, "DALnet/Read new memos") { |m| on_dal.call(m) { |n| tell.call(n, "memoserv", "READ NEW") } }
Zchat.menu(:network, "DALnet/Services buffer") { |_m| out.show }
Zchat.menu(:network, "DALnet/Script settings…") { |_m| Zchat.open_settings(ME) }

# ---- status bar: put ${script:dalnet} in the status format ------------------

Zchat.status_item(:dalnet) do
  network = Zchat.network
  next "" unless dal.call(network)
  nets[network].identified ? "NickServ ✓" : "NickServ ✗"
end

Zchat.on_unload { Zchat.remove_status_item(:dalnet) }
