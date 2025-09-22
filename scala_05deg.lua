-- scala_05deg.lua
-- Scala format reading by 0.5°
--
-- INTERFACE
--
-- RETURNS:
--   -- middle C frequency in Hz
--   scala.middle_c(): num
--
--   -- read a whole SCL string into an array of ratios; uses `error` if incorrect
--   scala.read_scl(text: string): array[num]
--
--   -- calculate frequencies (Hz) for MIDI keys given an above array of ratios
--   scala.midi_freqs(scale: array[num],
--                    start: num = 60,
--                    ref: num = 60,
--                    ref_freq: num = scala.middle_c(),
--                    first_note: num = 0,
--                    last_note: num = 127): array[num] -- frequencies for keys
--
-- LOCAL:
--   -- compare if two numbers are almost equal
--   isclose(x1: num, x2: num, rel_tol: num = 1e-09, abs_tol: num = 1e-14): bool
--
--   -- read a single interval line as in SCL, return a ratio like 1.5 (NOT cents like 701.96)
--   read_scl_line(line: string): num|nil
--


-- TODO:
--   - ???? reading (and accounting for) .kbm


local function isclose(x1, x2, rel_tol, abs_tol)
    -- naive version which sucks at handling infinities right:
    -- return abs(a-b) <= max(rel_tol * max(abs(a), abs(b)), abs_tol)
    -- THIS version is better though
    if x1 == x2 then
        -- short-circuit, also catch equal infinities
        return true
    end
    rel_tol = rel_tol or 1e-09
    abs_tol = abs_tol or 1e-14
    assert(rel_tol >= 0 and abs_tol >= 0, 'tolerances should be nonnegative')
    if type(x1) ~= 'number' or type(x2) ~= 'number' then
        return false
    end
    local diff = math.abs(x2 - x1)
    if diff == math.huge then
        return false
    end
    x1, x2 = math.abs(x1), math.abs(x2)
    return (((diff <= rel_tol * x2) or
             (diff <= rel_tol * x1)) or
            (diff <= abs_tol))
end

local function read_scl_line(s)
    assert(type(s) == 'string', 's should be a string')
    local cents = s:match('^%s*(-?%d+%.%d*)')
    if cents then
        return 2 ^ (tonumber(cents) / 1200)
    end
    local num, slash, denom = s:match('^%s*(%d+)(/?)(%d*)')
    if not num then
        return nil
    end
    if denom == '' and slash == '/' then
        return nil
    end
    return tonumber(num) / (tonumber(denom) or 1)
end

local scala = {}

local MIDDLE_C = 440 * 2 ^ (-9 / 12)
function scala.middle_c()
    return MIDDLE_C
end

local EXCLAM = string.byte("!")

function scala.read_scl(text)
    assert(type(text) == 'string', 'text should be a string')
    local size = nil
    local intervals = {}
    local lastNewline = 0
    local state = 0
    while lastNewline < #text do
        local lineStart = lastNewline + 1
        lastNewline = text:find("\n", lineStart)
        lastNewline = lastNewline or #text + 1
        if text:byte(lineStart) == EXCLAM then  -- comment
            goto continue
        end
        local line = text:sub(lineStart, lastNewline - 1)
        if state == 0 then  -- description
            state = 1
        elseif state == 1 then  -- size
            size = line:match('^%s*(%d+)%s*$')
            size = tonumber(size)
            if not size then
                error("expected scale size, got '" .. line .. "'", 2)
            end
            state = 2
        elseif state == 2 then  -- interval
            if lastNewline > #text and line:find('^%s+$') then
                break  -- an exception for usability: allow whitespace at the very end
            end
            interval = read_scl_line(line)
            if not interval then
                error("expected interval, got '" .. line .. "'", 2)
            end
            table.insert(intervals, interval)
        end
        ::continue::
    end
    if size ~= #intervals then
        error("scale size mismatch: stated " .. size .. ", parsed " .. #intervals, 2)
    end
    return intervals
end

function scala.midi_freqs(scale, start, ref, ref_freq, first_note, last_note)
    assert(type(scale) == 'table', 'scale should be a list of numbers')
    assert(#scale ~= 0, 'unison scales are allowed in SCL but not here')
    start = start or 60
    assert(type(start) == 'number', 'start should be a number')
    ref = ref or 60
    assert(type(ref) == 'number', 'ref should be a number')
    ref_freq = ref_freq or MIDDLE_C
    assert(ref_freq > 0, 'ref_freq should be positive')
    first_note = first_note or 0
    last_note = last_note or 127
    assert(first_note <= last_note, 'last_note should be larger or equal to first_note')
    
    local period = scale[#scale]
    local function degree_interval(degree)
        local periods = math.floor(degree / #scale)
        return scale[(degree % #scale) + 1] * period ^ periods
    end
    
    local zero_pitch = ref_freq / degree_interval(ref)
    local freqs = {}
    
    for note = first_note, last_note do
        local f = zero_pitch * degree_interval(note)
        table.insert(freqs, f)
    end
    return freqs
end

local function test()
    local i = read_scl_line
    assert(i('  5 %n') == 5, 'should parse ints')
    assert(i('41/30  tata') == 41 / 30, 'should parse fractions')
    assert(i(' 1200.') == 2, 'should parse cents')
    assert(i('-499.8 P4') == 2 ^ (-499.8 / 1200), 'should parse negative cents')
    assert(i('') == nil, 'should reject empty string')
    assert(i('-2/3') == nil, 'should reject negative ratios')
    assert(i('2/') == nil, 'should reject malformed ratios')
    assert(i('.') == nil, 'should PROBABLY reject a single dot')
    
    local function seq_str(seq, fmt)
        assert(type(seq) == 'table', 'seq should be a table')
        fmt = fmt or '%s'
        res = {}
        for n = 1, #seq do
            res[n] = string.format(fmt, seq[n])
        end
        return '{' .. table.concat(res, ', ') .. '}'
    end
    
    local function seq_close(seq1, seq2)
        if #seq1 ~= #seq2 then return false end
        for n = 1, #seq1 do
            if not isclose(seq1[n], seq2[n]) then
                return false
            end
        end
        return true
    end
    
    --[[local function assert_error_call(f, msg, ...)
        assert(pcall(f, ...) == false, msg)
    end]]
    
    do
        local text1 = [==[
! 100cet.scl
!
100 cents equal temperament
 1
!
 100.
        ]==]
        local text2 = "! 100cet.scl\n!\n100 cents equal temperament\n 1\n!\n 100. \n "
        local res1 = scala.read_scl(text1)
        assert(#res1 == 1, 'should have 1 entry')
        assert(isclose(res1[1], 2 ^ (1 / 12)), 'should equal 100c')
        local res2 = scala.read_scl(text2)
        --print(seq_str(res1, '%.3f'), seq_str(res2, '%.3f'))
        assert(seq_close(res1, res2), 'should give identical scales')
        local freqs = scala.midi_freqs(res1)
        assert(#freqs == 128, 'should have the full MIDI range of notes')
        assert(isclose(freqs[60 + 1], MIDDLE_C), 'should have middle C correct')
        assert(isclose(freqs[60 - 12 + 1], MIDDLE_C / 2), 'should have lower octaves')
        assert(isclose(freqs[60 + 12 + 1], MIDDLE_C * 2), 'should have higher octaves')
        local freqs2 = scala.midi_freqs(res1, 60, 69, 440, 0, 127)
        assert(seq_close(freqs, freqs2), 'should give equivalent mappings')
    end
    
    do
        local text = ("17-EDO tuning.\n17\n" ..
            "70.6\n141.2\n211.8\n282.4\n352.9\n423.5\n494.1\n564.7\n" ..
            "635.3\n705.9\n776.5\n847.1\n917.6\n988.2\n1058.8\n1129.4\n2/1")
        local scl = scala.read_scl(text)
        assert(#scl == 17, 'should have 17 entries')
        local edostep = 2 ^ (1 / 17)
        local REL_TOL = 1e-04
        assert(isclose(scl[1], edostep, REL_TOL), 'should be an equal division')
        for n = 1, 16 do
            assert(isclose(scl[n + 1] / scl[n], edostep, REL_TOL), 'should be an equal division')
        end
    end
    
    do
        local text = "Zarlino[7] JI (LmsLmLs)\n 7 \n!\n9/8\n5/4\n4/3\n3/2\n5/3\n15/8\n2/1"
        local scl = scala.read_scl(text)
        assert(#scl == 7, 'should have 7 entries')
        local freqs = scala.midi_freqs(scl, 1, 1, 1, 1, 15)
        assert(#freqs == 15, 'should allow custom mapping sizes')
        assert(isclose(freqs[0 + 1], 1), 'should have unison at scale start')
        assert(isclose(freqs[14 + 1], 2 ^ 2), 'should have two periods')
        assert(isclose(freqs[7 + 4 + 1], 3), 'should have 3')
    end
end

test()

return scala
