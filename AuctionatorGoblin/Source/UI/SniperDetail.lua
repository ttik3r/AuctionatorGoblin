-- The detail pane beside the Sniper lists (AGB-451): select a scan listing, a Recommended deal or a Flips row and it
-- says what to do about it: a verdict, three steps (buy, list, profit; each says on hover how its numbers were made), the
-- deposit, then the facts (lowest listing, normal value, price age) and the trust score with each check coloured by
-- whether it passed. One button at the bottom takes the next step of buying it. All of it is the model of
-- Ledger/SniperDetail.lua; nothing here computes a price. The lines scroll when they do not fit, the button stays.
local A = AGB
local L = A.L
local UI = A.UI
local S = UI.Skin
local C = S.C

local PAD = 12
local GAP = 6

-- Pixel height of a skin font (the text size setting moves it).
local function fh(key) return math.ceil(select(2, S.Fonts[key]:GetFont()) or 12) end

-- check.status -> colour: passed, did not pass, did not pass badly, no data
local TONE_COLOR = { good = "green", check = "gold", wait = "orange", skip = "muted" }
local TRUST_COLOR = { high = "green", medium = "gold", low = "red" }
local STATUS_COLOR = { ok = "green", warn = "orange", bad = "red", unknown = "dim" }

-- One check of a trust score as the panes list it: its points ("+10  ", "-15  ", none at 0) then its reason, in the
-- colour of its status. The Plan's detail panel lists its reasons the same way.
function UI.TrustCheckText(c)
  local pts = (c.points or 0) ~= 0 and string.format("%+d  ", c.points) or ""
  return S.Color(pts .. c.text, STATUS_COLOR[c.status] or "muted")
end

-- parent: the Sniper frame the pane sits on; opts.onClose(): the x button; opts.onItem(itemID): Market graph;
-- opts.button(model): the button's text ("": none), whether it takes a press, a note over it and whether that is bad;
-- opts.onPress(model): its press; opts.onTick(model): once a second (listings and quotes age with no event).
-- Returns { frame, Show(model, name), Hide(), Layout(), Key() }.
function UI.CreateSniperDetail(parent, opts)
  local d = { facts = {}, checks = {}, steps = {} }
  local f = S.Panel(parent, { role = "main" })
  f:Hide()
  d.frame = f

  d.close = S.FitWidth(S.Button(f, "x", 24, "compact", function() if opts.onClose then opts.onClose() end end), 24)
  d.title = S.Text(f, S.FONT_TITLE, "LEFT", C.head)
  d.title:SetWordWrap(false)
  d.item = S.FitWidth(S.Button(f, L["Market graph"], 100, "compact", function() if d.model and opts.onItem then opts.onItem(d.model.itemID) end end), 100)
  d.rule = S.Divider(f, C.label, 0.35)

  d.scroll = CreateFrame("ScrollFrame", nil, f)
  d.scroll:EnableMouseWheel(true)
  d.content = CreateFrame("Frame", nil, d.scroll)
  d.content:SetSize(200, 100)
  d.scroll:SetScrollChild(d.content)
  local sync = S.ScrollIndicator(f, d.scroll, d.content, 5)
  local function wheel(delta)
    local range = d.scroll:GetVerticalScrollRange() or 0
    d.scroll:SetVerticalScroll(math.max(0, math.min(range, (d.scroll:GetVerticalScroll() or 0) - delta * 36)))
    sync()
  end
  d.scroll:SetScript("OnMouseWheel", function(_, delta) wheel(delta) end)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta) wheel(delta) end)

  d.verdict = S.Text(d.content, S.FONT_NORMAL, "LEFT", C.text)
  d.when = S.Text(d.content, S.FONT_SMALL, "LEFT", C.muted)
  for i = 1, 3 do
    local s = S.Panel(d.content, { role = "side" })
    if i == 3 then -- the profit: what it is all for
      s.tint = s:CreateTexture(nil, "BACKGROUND", nil, 2)
      s.tint:SetAllPoints()
      S.SetColor(s.tint, C.green, 0.12)
    end
    s.num = S.Text(s, S.FONT_NORMAL, "CENTER", C.gold)
    s.num:SetText(tostring(i))
    s.amount = S.Text(s, S.FONT_NORMAL, "RIGHT", C.text)
    s.label = S.Text(s, S.FONT_SMALL, "LEFT", C.text)
    s.sub = S.Text(s, S.FONT_SMALL, "LEFT", C.muted)
    s.extra = S.Text(s, S.FONT_SMALL, "LEFT", C.muted)
    for _, fs in ipairs({ s.label, s.sub, s.extra }) do fs:SetWordWrap(true) end
    s:EnableMouse(true)
    s:SetScript("OnEnter", function(self)
      local v = d.model and d.model.view
      local tip = v and S.Tip(self, "ANCHOR_LEFT")
      if tip then tip:Help(A.FlipText.Explain(v, i)):Show() end
    end)
    s:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    d.steps[i] = s
  end
  d.deposit = S.Text(d.content, S.FONT_SMALL, "LEFT", C.text)
  d.depositHint = S.Text(d.content, S.FONT_SMALL, "LEFT", C.muted)
  d.depositHint:SetText(L["Back when it sells, lost if it expires"])
  d.sells = S.Text(d.content, S.FONT_SMALL, "LEFT", C.muted)
  d.planLines = { d.verdict, d.when, d.deposit, d.depositHint, d.sells }
  for _, fs in ipairs(d.planLines) do fs:SetWordWrap(true) end

  d.press = S.ActionButton(f, "", 100, nil, function() if d.model and opts.onPress then opts.onPress(d.model) end end)
  d.pressNote = S.Text(f, S.FONT_SMALL, "LEFT", C.text)
  d.pressNote:SetWordWrap(true)

  d.trustHead = S.Text(d.content, S.FONT_NORMAL, "LEFT", C.text)
  d.trustHead:SetWordWrap(true)
  d.note = S.Text(d.content, S.FONT_SMALL, "LEFT", C.muted)
  d.note:SetWordWrap(true)

  local function factRow(i)
    local r = d.facts[i]
    if r then return r end
    r = { label = S.Label(d.content, "", C.label), value = S.Text(d.content, S.FONT_NORMAL, "LEFT", C.text) }
    r.value:SetWordWrap(true)
    d.facts[i] = r
    return r
  end
  local function checkRow(i)
    local r = d.checks[i]
    if r then return r end
    r = S.Text(d.content, S.FONT_SMALL, "LEFT", C.text)
    r:SetWordWrap(true)
    d.checks[i] = r
    return r
  end

  -- Fill the lines from a model (Ledger/SniperDetail.lua Build) and the item's name.
  function d:Show(model, name)
    local fresh = not self.model or self.model.itemID ~= model.itemID or self.model.kind ~= model.kind
    self.model = model
    self.title:SetText(name or "")
    for i, fact in ipairs(model.facts) do
      local r = factRow(i)
      r.label:SetText(fact.label)
      r.value:SetText(fact.text)
    end
    self.nFacts = #model.facts
    local p = model.plan
    if p then
      local trust = model.trust
      self.verdict:SetText(S.Color(p.verdict, TONE_COLOR[p.tone])
        .. (p.trust and p.confident and S.Color(", " .. p.trust, TRUST_COLOR[trust.level]) or ""))
      self.when:SetText(p.when or "")
      for i, step in ipairs(p.steps) do
        local s = self.steps[i]
        s.label:SetText(step.title)
        s.sub:SetText(step.sub)
        s.extra:SetText(step.extra or "")
        s.amount:SetText(step.tone == "money" and S.Money(math.floor(step.amount + 0.5)) or step.tone == "profit" and S.Signed(math.floor(step.amount + 0.5))
          or step.tone == "unknown" and S.Color("?", "muted") or "")
      end
      self.deposit:SetText(p.deposit .. ": " .. (p.copper and S.Money(p.copper) or "?"))
      self.sells:SetText(p.sells)
    end
    local text, on, note, bad
    if p and opts.button then text, on, note, bad = opts.button(model) end
    self.press:SetLabel(text or "")
    self.press:SetEnabled(on == true)
    self.press:SetShown((text or "") ~= "")
    self.pressNote:SetText(note and S.Color(note, bad and "red" or "text") or "")
    local t = model.trust
    if t then
      self.trustHead:SetText(S.Color(L["Trust: %s (%d/100)"]:format(t.label, t.score), t.color))
    else
      self.trustHead:SetText(S.Color(L["Trust: not rated"], "dim"))
    end
    local n = t and #t.checks or 0
    for i = 1, n do
      local c = t.checks[i]
      checkRow(i):SetText(UI.TrustCheckText(c))
    end
    self.nChecks = n
    self.note:SetText(model.note or "")
    f:Show()
    if fresh then self.scroll:SetVerticalScroll(0) end
    self:Layout()
  end

  function d:Hide()
    self.model = nil
    f:Hide()
  end

  function d:Key() return self.model and self.model.itemID end

  function d:Layout()
    if not f:IsVisible() or not self.model then return end
    local W = f:GetWidth() or 0
    if W <= 0 then return end
    local closeH = self.close:GetHeight() or 24
    local headH = math.max(closeH, math.ceil(self.title:GetStringHeight() or fh("title")) + 2)
    self.close:ClearAllPoints()
    self.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -8 - (headH - closeH) / 2)
    self.title:ClearAllPoints()
    self.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -8)
    self.title:SetPoint("RIGHT", self.close, "LEFT", -8, 0)
    self.title:SetHeight(headH)
    local y = 8 + headH + 6
    -- a pet or other key that is no item has no peek to open
    local plan = self.model.plan ~= nil
    self.item:SetShown(self.model.itemID ~= nil)
    if self.model.itemID then
      self.item:ClearAllPoints()
      self.item:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
      y = y + math.ceil(self.item:GetHeight() or 24) + 6
    end
    self.rule:ClearAllPoints()
    self.rule:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    self.rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -y)
    y = y + 6
    local foot = 6
    if self.press:IsShown() then
      self.press:ClearAllPoints()
      self.press:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 8)
      self.press:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 8)
      foot = 8 + math.ceil(self.press:GetHeight() or 24) + 6
    end
    local noted = (self.pressNote:GetText() or "") ~= ""
    self.pressNote:SetShown(noted)
    if noted then
      self.pressNote:ClearAllPoints()
      self.pressNote:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, foot)
      self.pressNote:SetWidth(W - 2 * PAD)
      foot = foot + math.ceil(self.pressNote:GetStringHeight() or fh("small")) + 6
    end
    local sc = self.scroll
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    sc:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD - 6, foot)
    local cw = math.max(60, W - 2 * PAD - 6)
    self.content:SetWidth(cw)
    -- lines: the plan, each fact as its label over its value, the trust and its checks, the note
    local cy = 0
    local function place(fs, extra)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -cy)
      fs:SetWidth(cw)
      local h = math.max(fh("small"), math.ceil(fs:GetStringHeight() or 0))
      fs:SetHeight(h)
      cy = cy + h + (extra or 0)
    end
    for _, fs in ipairs(self.planLines) do fs:SetShown(plan and (fs:GetText() or "") ~= "") end
    for _, s in ipairs(self.steps) do s:SetShown(plan) end
    if plan then
      place(self.verdict, 1)
      if self.when:IsShown() then place(self.when) end
      cy = cy + 4
      for _, s in ipairs(self.steps) do
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -cy)
        s:SetWidth(cw)
        s.amount:ClearAllPoints()
        s.amount:SetPoint("TOPRIGHT", s, "TOPRIGHT", -6, -5)
        local numW = fh("normal") + 2
        s.num:ClearAllPoints()
        s.num:SetPoint("TOPLEFT", s, "TOPLEFT", 4, -5)
        s.num:SetWidth(numW)
        local x, sy = 4 + numW + 5, 5
        local amount = (s.amount:GetText() or "") ~= "" and math.ceil(s.amount:GetStringWidth() or 0) + 6 or 0
        for _, fs in ipairs({ s.label, s.sub, s.extra }) do
          local on = (fs:GetText() or "") ~= ""
          fs:SetShown(on)
          if on then
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", s, "TOPLEFT", x, -sy)
            fs:SetWidth(cw - x - 6 - (fs == s.label and amount or 0))
            local h = math.max(fh("small"), math.ceil(fs:GetStringHeight() or 0))
            fs:SetHeight(h)
            sy = sy + math.max(h, fs == s.label and amount > 0 and fh("normal") + 2 or 0) + 2
          end
        end
        s:SetHeight(sy + 3)
        cy = cy + sy + 3 + 3
      end
      cy = cy + 3
      place(self.deposit)
      place(self.depositHint, 3)
      place(self.sells, GAP + 4)
    end
    for i, r in ipairs(self.facts) do
      local on = i <= self.nFacts
      r.label:SetShown(on)
      r.value:SetShown(on)
      if on then place(r.label, 1); place(r.value, GAP) end
    end
    cy = cy + 2
    place(self.trustHead, 3)
    for i, fs in ipairs(self.checks) do
      local on = i <= self.nChecks
      fs:SetShown(on)
      if on then place(fs, 3) end
    end
    local hasNote = (self.note:GetText() or "") ~= ""
    self.note:SetShown(hasNote)
    if hasNote then cy = cy + GAP; place(self.note) end
    self.content:SetHeight(math.max(cy + 4, sc:GetHeight() or 0))
    local range = sc:GetVerticalScrollRange() or 0
    if (sc:GetVerticalScroll() or 0) > range then sc:SetVerticalScroll(range) end
    sync()
  end

  local since = 0
  f:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < 1 then return end
    since = 0
    if d.model and opts.onTick then opts.onTick(d.model) end
  end)
  f:SetScript("OnSizeChanged", function() d:Layout() end)
  S.OnRelayout(function() if f:IsVisible() then d:Layout() end end)
  return d
end
