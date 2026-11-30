--GregorioTeX Nabc Lua file.
--
--Copyright (C) 2014-2024 The Gregorio Project (see CONTRIBUTORS.md)
--
--This file is part of Gregorio.
--
--Gregorio is free software: you can redistribute it and/or modify
--it under the terms of the GNU General Public License as published by
--the Free Software Foundation, either version 3 of the License, or
--(at your option) any later version.
--
--Gregorio is distributed in the hope that it will be useful,
--but WITHOUT ANY WARRANTY; without even the implied warranty of
--MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
--GNU General Public License for more details.
--
--You should have received a copy of the GNU General Public License
--along with Gregorio.  If not, see <http://www.gnu.org/licenses/>.

-- this file contains lua functions used by GregorioTeX St. Gall ancient
-- neume support when called with LuaTeX.

-- GREGORIO_VERSION 6.2.0

local catcode_at_letter = luatexbase.catcodetables['gre@atletter']

local gregallaliases = {
  ["ci~"] = "cl>",
  ["pe~"] = "ta>",
  ["vs~"] = "ta>",
  ["pf~"] = "po>",
  ["sc~"] = "pe>2",
  ["sa~"] = "pe>2",
  ["suu1"] = "ta-",
  ["ppu1"] = "ta-",
  ["pfG"] = "sfM",
  ["cl~"] = "vi>",
  ["pr~"] = "vs>",
  ["visu2"] = "ci",
  ["vi-su2"] = "ci-",
  ["visu3"] = "ci1",
  ["visu1sux1"] = "ci>",
  ["clSsut1"] = "ciG",
  ["clSsu2"] = "ciG1",
  ["visu1suw1"] = "ciM",
  ["vi-su1suw1"] = "ciM-",
  ["visu1sut1"] = "ciS",
  ["visut2"] = "ciS1",
  ["visu2lsc3"] = "cilsc3",
  ["vipp2"] = "sc",
  ["vi-ppt2"] = "sc-",
  ["vipp3"] = "sc1",
  ["vi>pp2"] = "sc>",
  ["peppt1"] = "scG",
  ["vippt2"] = "scS",
  ["ta>ppt1"] = "sc~",
  ["clpp2"] = "sf",
  ["cl-ppt2"] = "sf-",
  ["cl>pp2"] = "sf>",
  ["toppt1"] = "sfG",
  ["clMpp2"] = "sfM1",
  ["clppt2"] = "sfS",
  ["clpp2lsc2"] = "sflsc2",
  ["ciSppt1"] = "vippt1su1sut1",
  ["cippt1"] = "vippt1su2",
  ["cippt1lsc3"] = "vippt1su2lsc3",
  ["cippu1"] = "vippu1su2",
  ["cippu1lsc3"] = "vippu1su2lsc3",
  ["clppt1"] = "toG",
  ["pf!cl~"] = "cl!po>",
  ["pf!cl~ppt1"] = "cl!po>ppt1"
}

local function gregallreadfont(fontname, font_id)
  local tab = {}
  local metrics = {}
  local fontdata = font.getfont(font_id)
  -- The unicodes table may be lazy-loaded, so iterating it may not
  -- return everything.  Attempting to retrieve the code point of a
  -- glyph that has not already been loaded will trigger the __index
  -- method in the metatable (implemented by the fontloader) to load
  -- the table until the glyph is found.  When iterating the
  -- unicodes, we want the whole table to be filled, so we try to
  -- access a non-existing glyph in order to force load the entire
  -- table.
  local ignored = fontdata.resources.unicodes['_this_is_hopefully_a_nonexistent_glyph_']
  -- Ink extents, read from the glyph bounding boxes and converted from font
  -- units to sp.  They place the bracket glyphs (ob, cb), which have no
  -- advance width, at the same distance from the ink of the neumes on both
  -- sides, whatever the side bearings of the neumes.
  local descriptions = fontdata.shared and fontdata.shared.rawdata
      and fontdata.shared.rawdata.descriptions
  local inkfactor = fontdata.size / (fontdata.units or 1000)
  for key, value in pairs(fontdata.resources.unicodes) do
    local g = fontdata.characters[value]
    local name = key:gsub("B", ">"):gsub("N", "-"):gsub("E", "!"):gsub("T", "~")
    if g and (value >= 0xe400) and (value < 0xf000) then
      tab[name] = "\\char" .. value
      metrics[name] = { width = g.width, height = g.height, depth = (g.depth and g.depth or 0) }
      local bb = descriptions and descriptions[value]
          and descriptions[value].boundingbox
      local m = metrics[name]
      if bb then
        -- Side bearings: blank space between the origin and the ink (lsb),
        -- and between the ink and the advance width (rsb).
        m.lsb = bb[1] * inkfactor
        m.rsb = g.width - bb[3] * inkfactor
      else
        m.lsb, m.rsb = 0, 0
      end
      if name == "ob" or name == "cb" then
        if bb then
          -- ob: how far the ink reaches to the left of the glyph origin, and
          -- the blank space between the end of the ink and the origin (the
          -- font's own distance to the neume);
          -- cb: how far the ink reaches to the right of the origin, and the
          -- blank space between the origin and the start of the ink.
          m.inkleft = math.max(0, -bb[1] * inkfactor)
          m.inkright = math.max(0, bb[3] * inkfactor - g.width)
          m.gap = (name == "ob") and -bb[3] * inkfactor or bb[1] * inkfactor
        else
          m.inkleft, m.inkright, m.gap = 0, 0, 0
        end
      end
    end
  end
  if fontname ~= "grelaon" then
    for key, value in pairs(gregallaliases) do
      if tab[value] and not tab[key] then
        tab[key] = tab[value]
        metrics[key] = metrics[value]
      end
    end
  end
  return tab, metrics
end

-- The three tables below are indexed by font name; see init_font.
local gregalltab = {}
local gregallmetrics = {}
local gregallfontsize = {}

-- Design size of a loaded font, by font id.  nabc_font_scale runs once per
-- parsed NABC string, i.e. once per neume, so the font table is looked up only
-- the first time each font id is seen.  'false' records "this font has no
-- size", so that a negative answer is cached too.
local fontsize_by_id = {}
local function current_font_size()
  local id = font.current()
  local size = fontsize_by_id[id]
  if size == nil then
    local fontdata = font.getfont(id)
    size = fontdata and fontdata.size or false
    fontsize_by_id[id] = size
  end
  return size
end

-- Factor by which the cached metrics of a NABC font must be multiplied to
-- match the font currently selected.  This makes it possible to use the same
-- NABC font at several sizes in one document.
local function nabc_font_scale(fontname)
  local reference = gregallfontsize[fontname]
  local current = current_font_size()
  if not reference or reference == 0 or not current then
    return 1
  end
  return current / reference
end

-- NABC alignment mode (per-voice, with global default):
-- 'full' = align to left of entire complex glyph descriptor (default)
-- 'neume' = align to left of neume (basic glyph + prepunctis), ignoring
--           significative letters
-- Index 0 = global default, 1..n = per-voice override
local nabc_alignment = { [0] = 'full' }

local function get_nabc_alignment(voice)
  return nabc_alignment[voice or 0] or nabc_alignment[0] or 'full'
end

local gregallneumekinds = { vi = 1, pu = 1, ta = 1, gr = 1, cl = 1, un = 1, pv = 1, pe = 1, po = 1, to = 1, ci = 1, sc = 1, pf = 1, sf = 1, tr = 1,
  st = 1, ds = 1, ts = 1, tg = 1, bv = 1, tv = 1, pr = 1, pi = 1, vs = 1, ["or"] = 1, sa = 1, pq = 1, qi = 1, ql = 1, pt = 1,
  un = 1, oc = 1, ni = 1,
  -- Opening and closing brackets around one or more neumes (same syntax as
  -- the Nocturnale Romanum patch): written as neumes of their own, e.g.
  -- "obpecb", or "ob/pe~" ... "cl-cb" across syllables.
  ob = 1, cb = 1 }
local gregalllskinds = { c = 1, t = 1, s = 1, l = 1, x = 1, ["+"] = 1, a = 1, al = 1, am = 1, b = 1, cm = 1, co = 1, cw = 1, d = 1, e = 1, eq = 1,
  ew = 1, f = 1, fid = 1, fr = 1, g = 1, h = 1, hp = 1, hn = 1, i = 1, im = 1, iv = 1, k = 1, lb = 1, lc = 1, len = 1,
  lm = 1, lp = 1, lt = 1, m = 1, md = 1, moll = 1, n = 1, nl = 1, nt = 1, p = 1, par = 1, pfec = 1, pm = 1, q = 1,
  sb = 1, sc = 1, sc = 1, simil = 1, simul = 1, sj = 1, sjc = 1, sjcm = 1, sm = 1, st = 1, sta = 1, su = 1, tb = 1,
  th = 1, tm = 1, tw = 1, v = 1, ve = 1, vol = 1,
  ["eq-"] = 1, equ = 1, simp = 1, simpl = 1, sp = 1 }
local grelaonltkinds = { i = 1, ["do"] = 1, dr = 1, dx = 1, ps = 1, qm = 1, sb = 1, se = 1, sj = 1, sl = 1, sn = 1, sp = 1, sr = 1, st = 1, us = 1 }

-- Parse a single base neume
local gregallparse_base = function (str, idx, len)
  local ret = str:sub(idx, idx + 1)
  local alt = {}
  local height = 5
  local alts = "MSG-><~"
  if idx >= len or not gregallneumekinds[ret] then return 1 end
  idx = idx + 2
  -- The alternation modifiers can be written in arbitrary order,
  -- canonicalize it and remove duplicates.
  while idx <= len and alts:find(str:sub(idx, idx)) do
    alt[str:sub(idx, idx)] = 1
    idx = idx + 1
  end
  for i = 1, 7 do
    local c = alts:sub(i, i)
    if alt[c] then ret = ret .. c end
  end
  -- This is followed by a single optional variant digit.
  if idx <= len and string.find("123456789", str:sub(idx, idx)) then
    ret = ret .. str:sub(idx, idx)
    idx = idx + 1
  end
  -- Ambitus not handled yet, neither during parsing, nor when
  -- typesetting.
  -- Optional height, h[a-np].
  if idx < len and str:sub(idx, idx) == "h" then
    local p = string.find("abcdefghijklmnp", str:sub(idx + 1, idx + 1))
    if not p then return 1 end
    height = p - 1
    idx = idx + 2
  end
  return 0, idx, ret, height
end

-- Parse one neume, which is one base neume or several base neumes
-- separated with ! characters, and all this followed by arbitrary
-- ls, pp and su modifiers.
local gregallparse_neume = function (str, idx, len)
  local err
  local bases = {}
  local heights = {}
  local pp = ''
  local su = ''
  local ls = {}
  local lsidx = 0
  local i = 1
  err, idx, bases[0], heights[0] = gregallparse_base(str, idx, len)
  if err == 1 then return 1 end
  while idx <= len and str:sub(idx, idx) == "!" do
    err, idx, bases[i], heights[i] = gregallparse_base(str, idx + 1, len)
    if err == 1 then return 1 end
    i = i + 1
  end
  while idx < len do
    local v = str:sub(idx, idx + 1)
    if v == "ls" then
      local idx2 = idx + 2
      while idx2 <= len and not string.find("123456789", str:sub(idx2, idx2)) do
        idx2 = idx2 + 1
      end
      if idx2 > len or not gregalllskinds[str:sub(idx + 2, idx2 - 1)] then return 1 end
      ls[lsidx] = str:sub(idx, idx2)
      lsidx = lsidx + 1
      idx = idx2 + 1
    elseif v == "lt" then
      local idx2 = idx + 2
      while idx2 <= len and not string.find("123456789", str:sub(idx2, idx2)) do
        idx2 = idx2 + 1
      end
      if idx2 > len or not grelaonltkinds[str:sub(idx + 2, idx2 - 1)] then return 1 end
      ls[lsidx] = str:sub(idx, idx2)
      lsidx = lsidx + 1
      idx = idx2 + 1
    elseif v == "su" or v == "pp" then
      local mod = ''
      idx = idx + 2
      local c = str:sub(idx, idx)
      if idx <= len and string.find("tuvwxyqnz", c) then
        mod = mod .. c
        idx = idx + 1
        c = str:sub(idx, idx)
      end
      -- Pre/subpuncta with height not supported yet
      -- the heights would need to be adjusted relatively to heights[0]
      if idx > len or not string.find("123456789", c) then return 1 end
      mod = mod .. c
      if v == "su" then su = su .. "su" .. mod else pp = pp .. "pp" .. mod end
      idx = idx + 1
    else break end
  end
  return 0, idx, bases, heights, ls, pp, su
end

local add_ls = function(base, pre, post, ls, position, glyphbox, lsbox, baseraise, lwidths, curlwidths, scale)
  local raise = 0
  if position == 3 or position == 6 or position == 9 then
    if position == 3 then
      raise = glyphbox.height - (lsbox.height-lsbox.depth)/2 + baseraise
    elseif position == 6 then
      raise = (glyphbox.height-glyphbox.depth)/2 - (lsbox.height+lsbox.depth)/2 + baseraise
    else
      raise = -glyphbox.depth - (lsbox.height+lsbox.depth)/2 + baseraise
    end
    local kern1 = curlwidths[position] - lwidths[12]
    curlwidths[position] = curlwidths[position] + lsbox.width
    local kern2 = lwidths[12] - curlwidths[position]
    if curlwidths[12] == 0 then
      curlwidths[12] = 1
      kern1 = 0
    end
    kern1 = kern1 * scale
    kern2 = kern2 * scale
    raise = raise * scale
    return base, pre, post..'\\kern '..string.format("%.3f",kern1)..'sp\\raise '..string.format("%.3f",raise)..'sp\\hbox{'..ls..'}\\kern '..string.format("%.3f",kern2)..'sp'
  elseif position == 2 or position == 8 then
    if position == 2 then
      raise = glyphbox.height + lsbox.depth + baseraise
    else
      raise = -glyphbox.depth - lsbox.height + baseraise
    end
    local kern1 = -math.max(glyphbox.width, lwidths[11])/2 - lwidths[position]/2 + curlwidths[position]
    curlwidths[position] = curlwidths[position] + lsbox.width
    local kern2 = - kern1 - lsbox.width
    if curlwidths[11] == 0 and glyphbox.width < lwidths[11] then
      curlwidths[11] = 1
      base = '\\kern '..string.format("%.3f",(lwidths[11] - glyphbox.width)/2 * scale)..'sp'..base
      kern1 = kern1 + (lwidths[11] - glyphbox.width)/2
    end
    kern1 = kern1 * scale
    kern2 = kern2 * scale
    raise = raise * scale
    return base..'\\kern '..string.format("%.3f",kern1)..'sp\\raise '..string.format("%.3f",raise)..'sp\\hbox{'..ls..'}\\kern '..string.format("%.3f",kern2)..'sp', pre, post
  else
    if position == 1 then
      raise = glyphbox.height - (lsbox.height-lsbox.depth)/2 + baseraise
    elseif position == 4 then
      raise = (glyphbox.height-glyphbox.depth)/2 - (lsbox.height+lsbox.depth)/2 + baseraise
    else
      raise = -glyphbox.depth - (lsbox.height+lsbox.depth)/2 + baseraise
    end
    local kern1 = curlwidths[position] - lwidths[position]
    curlwidths[position] = curlwidths[position] + lsbox.width
    local kern2 = lwidths[position] - curlwidths[position]
    if curlwidths[10] == 0 then
      curlwidths[10] = 1
      kern1 = lwidths[10] - lwidths[position]
    end
    kern1 = kern1 * scale
    kern2 = kern2 * scale
    raise = raise * scale
    return base, pre..'\\kern '..string.format("%.3f",kern1)..'sp\\raise '..string.format("%.3f",raise)..'sp\\hbox{'..ls..'}\\kern '..string.format("%.3f",kern2)..'sp', post
  end
end

local add_spacing = function(str, len, idx, ret)
  while idx <= len and (str:sub(idx, idx) == "/" or str:sub(idx, idx) == "`") do
    if idx < len and str:sub(idx, idx + 1) == "//" then
      ret = ret .. "\\gre@hskip \\gre@space@skip@nabclargerspace "
      idx = idx + 2
    elseif idx < len and str:sub(idx, idx + 1) == "``" then
      ret = ret .. "\\gre@hskip -\\gre@space@skip@nabclargerspace "
      idx = idx + 2
    elseif str:sub(idx, idx) == "/" then
      ret = ret .. "\\gre@hskip \\gre@space@skip@nabcinterelementspace "
      idx = idx + 1
    else
      ret = ret .. "\\gre@hskip -\\gre@space@skip@nabcinterelementspace "
      idx = idx + 1
    end
  end
  return idx, ret
end

-- Distance between the ink of a bracket and the ink of the neume it encloses,
-- in sp, or nil for the font's own distance (that of the opening bracket,
-- ob, from its origin).  Set by \gresetnabcbracketsep.
local nabc_bracket_sep = nil

local function set_nabc_bracket_sep(sep)
  nabc_bracket_sep = sep
end

local function bracket_sep(kind, scale)
  return nabc_bracket_sep or gregallmetrics[kind].ob.gap * scale
end

local function sp(x)
  return string.format("%.3f", x) .. 'sp'
end

-- A bracket glyph moved by #shift sp, with kerns that cancel out (the
-- glyph has no advance width).  It carries, as an attribute, how far its ink
-- reaches from its (moved) origin: to the left for ob, to the right for cb.
-- get_nabc_begin and get_nabc_end, in gregoriotex-syllable.lua, use it to
-- keep the neumes of neighbouring syllables clear of the brackets.
local function nabc_bracket_glyph(kind, scale, which, shift)
  local m = gregallmetrics[kind][which]
  local reach = math.max(1, tex.round(
      (which == "ob" and m.inkleft or m.inkright) * scale))
  local glyph = '{\\gre@attr@nabc@' .. which .. 'reach=' .. reach .. '\\relax '
      .. gregalltab[kind][which] .. '}'
  if shift == 0 then return glyph end
  return '\\kern ' .. sp(shift) .. glyph .. '\\kern ' .. sp(-shift)
end

-- NABC fonts already warned about having no bracket glyphs (ob/cb).
local nabc_nobrackets_warned = {}
local function nabc_warn_nobrackets(kind)
  if not nabc_nobrackets_warned[kind] then
    nabc_nobrackets_warned[kind] = true
    texio.write_nl('GregorioTeX warning: NABC font "' .. kind
        .. '" has no bracket glyphs (ob, cb); brackets are omitted.')
  end
end

local gregallparse_neumes = function(str, kind, voice)
  -- The metrics of a NABC font are read once, at the size the font had when it
  -- was first loaded (see init_font), so every metric-derived raise and kern
  -- has to be scaled to the size of the font actually selected.
  local scale = nabc_font_scale(kind)
  local len = str:len()
  local idx = 1
  local ret = ''
  local is_neume_mode = (get_nabc_alignment(voice) == 'neume')
  -- An opening bracket is held until the next neume is built, so that it
  -- can be placed to the left of that neume's left significative letters.
  local pending_ob = false
  -- Explicit spacing written between a pending opening bracket and its
  -- neume (e.g. "ob/pe~"), kept so that it stays between the two.
  local pending_ob_spacing = ''
  -- Whether something has already been emitted for this NABC string: only
  -- the first neume sits at the note anchor, where left overflow matters.
  local emitted_any = false
  -- Right side bearing (sp) of the last neume emitted, for a closing
  -- bracket after it; nil when there is none.
  local last_rsb = nil
  idx, ret = add_spacing(str, len, idx, ret)
  while idx <= len do
    local err, bases, heights, ls, pp, su, lscount
    err, idx, bases, heights, ls, pp, su = gregallparse_neume (str, idx, len)
    if err == 1 then return ret .. "ERR" end
    local bracket = (not bases[1]) and (bases[0] == "ob" or bases[0] == "cb") and bases[0]
    if bracket and not gregalltab[kind][bracket] then
      nabc_warn_nobrackets(kind)
    elseif bracket == "ob" then
      pending_ob = true
      pending_ob_spacing = ''
    elseif bracket == "cb" then
      -- The closing bracket has no advance width, so it does not take part
      -- in the alignment of the neume.  After a neume, it is moved so that
      -- its ink lies at the bracket distance from the ink of the neume
      -- (plus any explicit spacing written between them), whatever the
      -- neume's right side bearing.
      local shift = 0
      if last_rsb then
        shift = bracket_sep(kind, scale)
            - (last_rsb + gregallmetrics[kind].cb.gap * scale)
      end
      ret = ret .. nabc_bracket_glyph(kind, scale, "cb", shift)
      emitted_any = true
      last_rsb = nil
    end
    if not bracket then
    last_rsb = nil -- set again below if the neume is built
    local base = bases[0]
    local i = 1
    while bases[i] do
      base = base .. "!" .. bases[i]
      local h = heights[i] - heights[0]
      if h ~= 0 then
        h = h + 5
        if h < 0 or h > 14 then
          base = "ERR"
          break
        end
        base = base .. string.sub("abcdefghijklmnp", h + 1, h + 1)
      end
      i = i + 1
    end
    local ls5 = ''
    lscount = 0
    while ls[lscount] do
      if not gregalltab[kind][ls[lscount]:sub(1, -2)] then base = "ERR" end
      if tonumber(ls[lscount]:sub(-1, -1)) == 5 then
        ls5 = ls5 .. ls[lscount]
        ls[lscount] = ''
      end
      lscount = lscount + 1
    end
    -- Accumulate per-position LS widths from ALL original entries,
    -- before font resolution may clear ls[i] for combined glyphs.
    -- This ensures overflow widths (lwidths[10]/[12]) are correct
    -- even when LS are baked into a combined font glyph.
    local all_lwidths = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    for i = 0, lscount - 1 do
      if ls[i] ~= '' then
        local p = tonumber(ls[i]:sub(-1, -1))
        local l = ls[i]:sub(1, -2)
        if gregallmetrics[kind][l] then
          all_lwidths[p] = all_lwidths[p] + gregallmetrics[kind][l].width
        end
      end
    end
    if base ~= "ERR" then
      local l = {}
      function l.try (kind, base, parts, pp, su, ls5, ls)
        if parts == 2 and pp ~= '' and su ~= '' and gregalltab[kind][base .. pp .. su .. ls5 .. ls] then return base .. pp .. su .. ls5 .. ls, '', '' end
        -- Prefer subpunctis over prepunctis.
        if parts == 1 and su ~= '' and gregalltab[kind][base .. su .. ls5 .. ls] then return base .. su .. ls5 .. ls, pp, '' end
        if parts == 1 and pp ~= '' and gregalltab[kind][base .. pp .. ls5 .. ls] then return base .. pp .. ls5 .. ls, '', su end
        -- Prefer subpunctis over significative letters.
        if parts == 0 and su ~= '' and ls ~= '' and gregalltab[kind][base .. su .. ls5] then return nil, pp, su end
        if parts == 0 and gregalltab[kind][base .. ls5 .. ls] then return base .. ls5 .. ls, pp, su end
        return nil, pp, su
      end
      local r = nil
      local ppsuparts = 0
      if pp ~= '' then ppsuparts = 1 end
      if su ~= '' then ppsuparts = ppsuparts + 1 end
      -- We assume here no character in the font has more than three
      -- significative letters.  Significative letters with position 5
      -- are always required to be in font and have preference over
      -- pre/subpunctis and other significative letters.
      local allparts = ppsuparts + lscount
      if lscount >= 3 then allparts = ppsuparts + 3 end
      -- Try to match as many parts (ls sequences, pp string, su string) as possible
      -- except that for ls accept any of ls sequences only if we have all of them.
      for parts = allparts, 0, -1 do
        if lscount == 3 and parts >= 3 and parts <= 3 + ppsuparts then
          r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[0] .. ls[1] .. ls[2])
          if (not r) and ls[0] ~= '' and ls[1] ~= '' and ls[2] ~= '' then
            local p0 = tonumber(ls[0]:sub(-1, -1))
            local p1 = tonumber(ls[1]:sub(-1, -1))
            local p2 = tonumber(ls[2]:sub(-1, -1))
            if (p0 ~= p1) and (p0 ~= p2) and (p1 ~= p2) then
              r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[1] .. ls[0] .. ls[2])
              if not r then r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[0] .. ls[2] .. ls[1]) end
              if not r then r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[1] .. ls[2] .. ls[0]) end
              if not r then r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[2] .. ls[0] .. ls[1]) end
              if not r then r, pp, su = l.try(kind, base, parts - 3, pp, su, ls5, ls[2] .. ls[1] .. ls[0]) end
            end
          end
          if r then
            ls[0] = ''
            ls[1] = ''
            ls[2] = ''
            break
          end
          if r then break end
        end
        if lscount == 2 and parts >= 2 and parts <= 2 + ppsuparts then
          r, pp, su = l.try(kind, base, parts - 2, pp, su, ls5, ls[0] .. ls[1])
          if (not r) and ls[0] ~= '' and ls[1] ~= '' and (tonumber(ls[0]:sub(-1, -1)) ~= tonumber(ls[1]:sub(-1, -1))) then
            r, pp, su = l.try(kind, base, parts - 2, pp, su, ls5, ls[1] .. ls[0])
          end
          if r then
            ls[0] = ''
            ls[1] = ''
            break
          end
          if r then break end
        end
        if lscount == 1 and parts >= 1 and parts <= 1 + ppsuparts then
          r, pp, su = l.try(kind, base, parts - 1, pp, su, ls5, ls[0])
          if r then
            ls[0] = ''
            break
          end
        end
        r, pp, su = l.try(kind, base, parts, pp, su, ls5, '')
        if r then break end
      end
      if not r or (pp ~= '' and not gregalltab[kind][pp]) or (su ~= '' and not gregalltab[kind][su]) then
        base = "ERR"
      else
        base = gregalltab[kind][r]
        local above = ''
        local below = ''
        local rmetrics = { width = gregallmetrics[kind][r].width,
                           height = gregallmetrics[kind][r].height,
                           depth = gregallmetrics[kind][r].depth }
        -- Should the pre and subpuncta be somehow specially positioned
        -- against the base neume?
        if pp ~= '' then
          base = gregalltab[kind][pp] .. base
          rmetrics.width = rmetrics.width + gregallmetrics[kind][pp].width
          rmetrics.height = math.max (rmetrics.height, gregallmetrics[kind][pp].height)
          rmetrics.depth = math.max (rmetrics.height, gregallmetrics[kind][pp].depth)
        end
        if su ~= '' then
          base = base .. gregalltab[kind][su]
          rmetrics.width = rmetrics.width + gregallmetrics[kind][su].width
          rmetrics.height = math.max (rmetrics.height, gregallmetrics[kind][su].height)
          rmetrics.depth = math.max (rmetrics.height, gregallmetrics[kind][su].depth)
        end
        local baseraise = 0
        if heights[0] ~= 5 then
          baseraise = (heights[0] - 5) * gregallmetrics[kind].cl.height / 4
          local attrval = tex.round(baseraise * scale)
          base = '\\global\\setattribute\\gre@attr@nabc@baseraise{'..attrval..'}'
              ..'\\raise '..string.format("%.3f",baseraise * scale)..'sp\\hbox{'..base..'}'
              ..'\\global\\unsetattribute{\\gre@attr@nabc@baseraise}'
        end
        local lwidths = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
        local curlwidths = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
        for i = 0, lscount - 1 do
          if ls[i] ~= '' then
            local p = tonumber(ls[i]:sub(-1, -1))
            local l = ls[i]:sub(1, -2)
            lwidths[p] = lwidths[p] + gregallmetrics[kind][l].width
          end
        end
        lwidths[10] = math.max (lwidths[1], lwidths[4], lwidths[7])
        lwidths[11] = math.max (lwidths[2], lwidths[8])
        lwidths[12] = math.max (lwidths[3], lwidths[6], lwidths[9])
        -- For alignment overflow purposes, use the pre-resolution widths
        -- so that LS baked into combined glyphs are still accounted for.
        local overflow_left  = math.max(all_lwidths[1], all_lwidths[4], all_lwidths[7])
        local overflow_right = math.max(all_lwidths[3], all_lwidths[6], all_lwidths[9])
        local pre = ''
        local post = ''
        for i = 0, lscount - 1 do
          if ls[i] ~= '' then
            local p = tonumber(ls[i]:sub(-1, -1))
            local l = ls[i]:sub(1, -2)
            local lstr = gregalltab[kind][l]
            base, pre, post = add_ls(base, pre, post, lstr, p, rmetrics, gregallmetrics[kind][l], baseraise, lwidths, curlwidths, scale)
          end
        end
        base = pre..base..post
        -- Apply alignment offset: in 'neume' mode, shift left by the
        -- width of left-side significative letters (positions 1, 4, 7)
        -- so that the neume (base glyph + prepunctis) is the reference.
        -- Also set \gre@dimen@nabcleftoverflow so the TeX layer can
        -- reserve space at the note level and prevent overlap with the
        -- previous element.
        --
        -- A pending opening bracket goes before the left significative
        -- letters.  At the anchor in 'neume' mode it is left out of the
        -- alignment like those letters: its ink width is added to the left
        -- overflow (space reserved before the note) and the neume does not
        -- move.  Otherwise (in 'full' mode, or after other neumes of the same
        -- string) the bracket is part of the descriptor: a kern makes room
        -- for its ink, which lies to the left of the glyph origin.
        --
        -- Ink margins of the neume as built: the left side bearing of its
        -- leftmost glyph (left significative letters, else prepunctis, else
        -- the basic glyph) and the right side bearing of its rightmost glyph
        -- (right letters, else subpunctis, else the basic glyph).  The
        -- brackets are placed against the ink, not the advance width.
        local nm = gregallmetrics[kind]
        local first_lsb, neume_rsb
        for i = 0, lscount - 1 do
          if ls[i] ~= '' then
            local p = tonumber(ls[i]:sub(-1, -1))
            local lm = nm[ls[i]:sub(1, -2)]
            if p == 1 or p == 4 or p == 7 then
              first_lsb = first_lsb and math.min(first_lsb, lm.lsb) or lm.lsb
            elseif p == 3 or p == 6 or p == 9 then
              neume_rsb = neume_rsb and math.min(neume_rsb, lm.rsb) or lm.rsb
            end
          end
        end
        if not first_lsb then
          first_lsb = (pp ~= '' and nm[pp] or nm[r]).lsb
        end
        if not neume_rsb then
          neume_rsb = (su ~= '' and nm[su] or nm[r]).rsb
        end
        last_rsb = neume_rsb * scale
        --
        -- The pending opening bracket is moved so that its ink lies at the
        -- bracket distance from the ink of the neume (plus any explicit
        -- spacing written between them).  obink: how far its ink then
        -- reaches to the left of the start of the neume (letters included).
        local obglyph, obink = '', 0
        if pending_ob then
          local shift = (nm.ob.gap + first_lsb) * scale - bracket_sep(kind, scale)
          obglyph = nabc_bracket_glyph(kind, scale, "ob", shift)
              .. pending_ob_spacing
          obink = math.max(0, nm.ob.inkleft * scale - shift)
          pending_ob = false
          pending_ob_spacing = ''
        end
        if is_neume_mode and not emitted_any then
          local ov = overflow_left * scale
          if ov > 0 then
            base = '\\kern -' .. sp(ov) .. obglyph .. base
          else
            base = obglyph .. base
          end
          if ov + obink > 0 then
            base = '\\global\\gre@dimen@nabcleftoverflow=' .. sp(ov + obink) .. base
          end
        else
          if is_neume_mode and overflow_left > 0 then
            local overflow_sp = string.format("%.3f", overflow_left * scale)
            base = '\\global\\gre@dimen@nabcleftoverflow=' .. overflow_sp .. 'sp'
                .. '\\kern -' .. overflow_sp .. 'sp' .. base
          end
          if obglyph ~= '' then
            base = '\\kern ' .. sp(obink) .. obglyph .. base
          end
        end
        -- Communicate right-side significative letter width to TeX.
        -- In 'neume' + 'center' mode, the centering computation ignores
        -- this width so the neume glyph is centered on the GABC note
        -- group, mirroring the left-side exclusion.
        local rdim = '\\gre@dimen@nabcrightoverflow@'
            .. (voice == 1 and 'i' or 'ii')
        if is_neume_mode and overflow_right > 0 then
          local rval = string.format("%.3f", overflow_right * scale)
          base = base .. '\\global' .. rdim .. '='
              .. rval .. 'sp'
        else
          base = base .. '\\global' .. rdim .. '=0sp'
        end
      end
    end
    ret = ret .. base
    emitted_any = true
    end -- not bracket
    if pending_ob then
      -- Spacing after a pending opening bracket belongs between the
      -- bracket and its neume, not before the bracket.
      local spacing
      idx, spacing = add_spacing(str, len, idx, '')
      pending_ob_spacing = pending_ob_spacing .. spacing
    else
      idx, ret = add_spacing(str, len, idx, ret)
    end
  end
  -- An opening bracket with no neume after it in this string (the bracketed
  -- neume is in the next syllable): emitted on its own, at the font's own
  -- position.
  if pending_ob then
    local obink = gregallmetrics[kind].ob.inkleft * scale
    local obglyph = nabc_bracket_glyph(kind, scale, "ob", 0) .. pending_ob_spacing
    if is_neume_mode and not emitted_any then
      ret = ret .. '\\global\\gre@dimen@nabcleftoverflow=' .. sp(obink) .. obglyph
    else
      ret = ret .. '\\kern ' .. sp(obink) .. obglyph
    end
  end
  return ret
end

local function init_font(fontname)
  if not gregalltab[fontname] then
    local id = font.current()
    gregalltab[fontname], gregallmetrics[fontname] = gregallreadfont(fontname, id)
    local fontdata = font.getfont(id)
    gregallfontsize[fontname] = fontdata and fontdata.size or 0
  end
end

local function print_nabc(nabc)
  tex.sprint(catcode_at_letter, nabc)
end

local function set_nabc_alignment(mode, voice)
  if mode == 'neume' or mode == 'full' then
    if voice then
      nabc_alignment[voice] = mode
    else
      -- Setting without voice resets all per-voice overrides
      nabc_alignment = { [0] = mode }
    end
  else
    texio.write_nl('Warning: unknown nabc alignment mode "'..mode..'", using "full".')
    if voice then
      nabc_alignment[voice] = 'full'
    else
      nabc_alignment = { [0] = 'full' }
    end
  end
end

gregoriotex.parse_nabc = gregallparse_neumes
gregoriotex.print_nabc = print_nabc
gregoriotex.init_nabc_font = init_font
gregoriotex.nabc_font_tables = gregalltab
gregoriotex.set_nabc_alignment = set_nabc_alignment
gregoriotex.set_nabc_bracket_sep = set_nabc_bracket_sep
