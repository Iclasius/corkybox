-- Anti-répétition : une action par clé toutes les `interval` millisecondes.
function Corky.RateLimiter(now)
    local last = {}
    local limiter = {}

    function limiter.allow(player, action, interval)
        local time = now()
        local actions = last[player]
        if not actions then
            actions = {}
            last[player] = actions
        end
        if actions[action] and time - actions[action] < interval then return false end
        actions[action] = time
        return true
    end

    function limiter.forget(player)
        last[player] = nil
    end

    return limiter
end
