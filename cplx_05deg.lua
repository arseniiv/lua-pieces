-- cplx_05deg.lua
-- useful complex number utilities by 0.5°
--
-- INTERFACE
--   NB no heterogeneous operations: complex can't mix with real
--      instead, use cplx.new(x), z.re, z:times_r(x), z:times_i(x)
--
-- RETURNS:
--   cplx.new(re: num = 0, im: num = 0): cplx
--   cplx.expi(phase: num): cplx
--   cplx.isclose(x1: num, x2: num, rel_tol: num = 1e-09, abs_tol: num = 1e-14): bool
--   cplx.isclose(x1: cplx, x2: cplx, rel_tol: num = 1e-09, abs_tol: num = 1e-14): bool
--
-- METHODS:
--   z + z, z - z, -z, z * z, z / z
--   z ^ x  [NB x is real]
--   z == z, z ~= z, tostring(z)
--   z:conj(), z:arg(), z:norm(), z:sqr_norm(), z:normalized()
--   z:times_r(x), z:times_i(x = 1)
--   z:sqr(), z:sqrt()  [NB no de Moivre, less calculations]
--


-- TODO check if making things like:
--   local sqrt, atan2 = math.sqrt, math.atan2
-- can make things faster, or LuaJIT optimizes this alright

-- TODO? might be useful in esoteric signal processing:
-- sin  cos  tan  sinh  cosh  tanh
-- asin acos atan asinh acosh atanh
-- exp log proj [dot wedge]

local ffi = require('ffi')
local C = ffi.C
ffi.cdef[[
double hypot(double x, double y);
]]

local cplx_meta = {__index = {}}

local function _new(re, im)
    local z = {re = re or 0, im = im or 0}
    setmetatable(z, cplx_meta)
    return z
end

function cplx_meta.__add(z, w)
    return _new(z.re + w.re, z.im + w.im)
end

function cplx_meta.__sub(z, w)
    return _new(z.re - w.re, z.im - w.im)
end

function cplx_meta.__unm(z)
    return _new(-z.re, -z.im)
end

function cplx_meta.__mul(z, w)
    return _new(z.re * w.re - z.im * w.im,
                z.im * w.re + z.re * w.im)
end

function cplx_meta.__div(z, w)
    local denorm = 1 / (w.re ^ 2 + w.im ^ 2)
    local re = z.re * w.re + z.im * w.im
    local im = z.im * w.re - z.re * w.im
    return _new(re * denorm, im * denorm)
end

-- only real exponents supported
function cplx_meta.__pow(z, x)
    local phase = math.atan2(z.im, z.re) * x
    local norm = C.hypot(z.re, z.im) ^ x
    return _new(norm * math.cos(phase), norm * math.sin(phase))
end

-- this one is not that useful given those are floats
function cplx_meta.__eq(z, w)
    return z.re == w.re and z.im == w.im
end

function cplx_meta.__tostring(z)
    return z.re .. 'j' .. z.im
end

function cplx_meta.__index.conj(z)
    return _new(z.re, -z.im)
end

function cplx_meta.__index.sqr_norm(z)
    return z.re ^ 2 + z.im ^ 2
end

function cplx_meta.__index.norm(z)
    return C.hypot(z.re, z.im)
end

function cplx_meta.__index.normalized(z)
    local denorm = 1 / C.hypot(z.re, z.im)
    return _new(z.re * denorm, z.im * denorm)
end

function cplx_meta.__index.times_i(z, x)
    x = x or 1
    return _new(-z.im * x, z.re * x)
end

function cplx_meta.__index.times_r(z, x)
    return _new(z.re * x, z.im * x)
end

function cplx_meta.__index.arg(z)
    return math.atan2(z.im, z.re)
end

function cplx_meta.__index.sqr(z)
    return _new(z.re ^ 2 - z.im ^ 2,
                z.im * z.re * 2)
end

function cplx_meta.__index.sqrt(z)
    norm = C.hypot(z.re, z.im)
    return _new(math.sqrt(0.5 * (norm + z.re)),
                math.sqrt(0.5 * (norm - z.re)))
end

local cplx = {new = _new}

function cplx.expi(phase)
    return _new(math.cos(phase), math.sin(phase))
end

function cplx.isclose(x1, x2, rel_tol, abs_tol)
    -- naive version which sucks at handling infinities right:
    -- return abs(a-b) <= max(rel_tol * max(abs(a), abs(b)), abs_tol)
    -- THIS version is better though
    if x1 == x2 then
        -- short-circuit, also catch equal infinities
        return true
    end
    rel_tol = rel_tol or 1e-09
    abs_tol = abs_tol or 1e-14
    assert(rel_tol >= 0 and abs_tol >= 0,
           'tolerances should be nonnegative')
    local diff
    if type(x1) == 'number' and type(x2) == 'number' then
        diff = math.abs(x2 - x1)
        x1, x2 = math.abs(x1), math.abs(x2)
    elseif getmetatable(x1) == cplx_meta and
           getmetatable(x2) == cplx_meta then
        diff = (x1 - x2):norm()
        x1, x2 = x1:norm(), x2:norm()
    else
        return false
    end
    if diff == math.huge then
        return false
    end
    return (((diff <= rel_tol * x2) or
             (diff <= rel_tol * x1)) or
            (diff <= abs_tol))
end

-- a couple of tests
local function test()
    local c = cplx.new
    local expi = cplx.expi
    local isclose = cplx.isclose
    assert(c(1, 2).re == 1 and c(1, 2).im == 2, 'BROKEN complex ctor')
    assert(c(1, 2) == c(1, 2), 'BROKEN complex equality')
    assert(c(1, 2) ~= c(5, 2), 'BROKEN complex equality')
    assert(c(1, 2) + c(3, -4) == c(4, -2), 'BROKEN complex addition')
    assert(-c(1, 2) == c(-1, -2), 'BROKEN complex unary minus')
    assert(c(1, 3) - c(2, 1) == c(-1, 2), 'BROKEN complex subtraction')
    assert(c(1, 2) * c(0, 3) == c(-6, 3), 'BROKEN complex multiplication')
    assert(c(1, 2):sqr_norm() == 5, 'BROKEN complex norm square')
    assert(c(1, 2):norm() == math.sqrt(5), 'BROKEN complex norm')
    assert(isclose(c(-4, 3):normalized(), c(-4 / 5, 3 / 5)), 'BROKEN complex normalized')
    assert(c(-4, 3):times_r(-2) == c(8, -6), 'BROKEN complex times real')
    assert(c(-4, 3):times_i(2) == c(-6, -8), 'BROKEN complex times imag')
    assert(c(-4, 3):times_i() == c(-3, -4), 'BROKEN complex times imag')
    assert(c(3, 3):arg() == math.pi / 4, 'BROKEN complex arg')
    assert((c(4, -1) * c(2, 3)) / c(2, 3) == c(4, -1), 'BROKEN complex division')
    assert(c(3, -5) ^ 2 == c(3, -5) * c(3, -5), 'BROKEN complex power')
    assert(c(1, 2):conj() == c(1, -2), 'BROKEN complex conjugate')
    assert(c(1, 2):sqr() == c(-3, 4), 'BROKEN complex square')
    assert(c(-3, 4):sqrt() == c(1, 2), 'BROKEN complex square root')
    assert(isclose(expi(math.pi / 2), c(0, 1)), 'BROKEN phasor')
end
test()

return cplx
