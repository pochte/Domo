-- ============================================================================
-- BATCH C:
--   1. Global Silence Mode (suppresses all add_to_chat EXCEPT Display/Settings)
--   2. Battle Distance 0.1-Step Interactive Slider Helper + Inline Value Label
-- ============================================================================

local BatchCSilenceSlider = {}

BatchCSilenceSlider.silence_mode = false

-- Categories allowed even when Silence Mode is ON:
local ALLOWED_CATEGORIES = {
    settings = true,
    display  = true,
    commands = true,
}

function BatchCSilenceSlider.toggle_silence()
    BatchCSilenceSlider.silence_mode = not BatchCSilenceSlider.silence_mode
    BatchCSilenceSlider.chat('Silence Mode: ' .. (BatchCSilenceSlider.silence_mode and 'ON' or 'OFF'), 'settings')
    return BatchCSilenceSlider.silence_mode
end

function BatchCSilenceSlider.chat(msg, category)
    if BatchCSilenceSlider.silence_mode and not ALLOWED_CATEGORIES[(category or ''):lower()] then
        return
    end
    windower.add_to_chat(207, '[Domo] ' .. tostring(msg))
end

-- Rounds to exact 0.1 increments for RNG/COR weapon sweet spots
function BatchCSilenceSlider.snap_tenth(val, min_v, max_v)
    local clamped = math.max(min_v, math.min(max_v, val))
    return math.floor(clamped * 10 + 0.5) / 10
end

-- Converts a mouse click X coordinate along a horizontal slider bar into a 0.1-snapped value
function BatchCSilenceSlider.value_from_click(click_x, bar_x, bar_width, min_v, max_v)
    if bar_width <= 0 then return min_v end
    local ratio = math.max(0, math.min(1, (click_x - bar_x) / bar_width))
    local raw = min_v + ratio * (max_v - min_v)
    return BatchCSilenceSlider.snap_tenth(raw, min_v, max_v)
end

-- Computes fill width (in pixels) for Bar.png inside BarBG.png
function BatchCSilenceSlider.fill_width(val, min_v, max_v, bar_width)
    if max_v <= min_v then return 0 end
    local ratio = math.max(0, math.min(1, (val - min_v) / (max_v - min_v)))
    return math.floor(bar_width * ratio + 0.5)
end

-- Formats inline slider readout at the end of the bar: e.g. "Combat Radius: [====|----]  6.5y"
function BatchCSilenceSlider.format_row_label(title, val)
    return string.format('%s: %.1fy', title, val)
end

return BatchCSilenceSlider
