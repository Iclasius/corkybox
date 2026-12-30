-- Règles pures d'un album : validation, type et prix.
Corky.Album = {}

local A = Corky.Album
local V = Corky.Validation

function A.type(config, trackCount)
    if trackCount <= config.types.single then return 'single' end
    if trackCount <= config.types.ep then return 'ep' end
    return 'album'
end

-- Montant entier, toujours calculé côté serveur.
function A.price(price, albumType, trackCount)
    if price.mode == 'track' then return price.perTrack * trackCount end
    return price.flat[albumType]
end

local function optional(value, maxLength)
    if value == nil or value == '' then return '' end
    -- Les retours à la ligne sont acceptés dans les textes longs.
    if type(value) ~= 'string' then return nil end
    return V.text((value:gsub('[\r\n\t]+', ' ')), 0, maxLength)
end

-- Renvoie l'album nettoyé, ou nil, la clé du champ refusé et le numéro de piste.
function A.validate(data, catalogue, sources)
    if type(data) ~= 'table' then return nil, 'invalid_title' end
    local out = {}
    out.title = V.text(data.title, 2, 80)
    if not out.title then return nil, 'invalid_title' end
    out.artist = V.text(data.artist, 2, 60)
    if not out.artist then return nil, 'invalid_artist' end
    out.label = optional(data.label, 60)
    if not out.label then return nil, 'invalid_label' end
    out.description = optional(data.description, 500)
    if not out.description then return nil, 'invalid_description' end
    out.other = optional(data.other, 500)
    if not out.other then return nil, 'invalid_other' end
    out.year = V.integer(data.year, 1900, 2100)
    if not out.year then return nil, 'invalid_year' end
    -- Genre de la liste, ou écrit à la main (30 caractères au plus).
    out.genre = V.text(data.genre, 2, 30)
    if not out.genre then return nil, 'invalid_genre' end
    out.explicit = data.explicit == true
    out.cover = Corky.Sources.cover(sources, catalogue, data.cover)
    if not out.cover then return nil, 'invalid_cover' end

    local tracks = data.tracks
    if type(tracks) ~= 'table' or #tracks < 1 or #tracks > catalogue.maxTracks then
        return nil, 'invalid_tracks'
    end
    out.tracks = {}
    for index = 1, #tracks do
        local track = tracks[index]
        if type(track) ~= 'table' then return nil, 'invalid_track_title', index end
        local title = V.text(track.title, 1, 80)
        if not title then return nil, 'invalid_track_title', index end
        local source = Corky.Sources.audio(sources, track.sourceType, track.sourceRef)
        if not source then return nil, 'invalid_track_source', index end
        local duration = track.duration ~= nil and V.integer(track.duration, 1, 7200) or nil
        out.tracks[index] = {
            title = title, sourceType = source.type, sourceRef = source.ref, duration = duration,
        }
    end
    out.type = A.type(catalogue, #out.tracks)
    return out
end
