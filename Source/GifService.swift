import Foundation
import Cocoa
import CryptoKit

public enum GifProvider: String, CaseIterable, Identifiable {
    case all = "All"
    case gifs = "GIFs"
    case stickers = "Stickers"

    public var id: String { self.rawValue }
}

public struct GifItem: Identifiable, Hashable, Equatable, Codable {
    public let id: String
    public let title: String
    public let previewUrl: String
    public let fullUrl: String
    public let category: String
    public let keywords: [String]
    public let source: String
    public let width: CGFloat
    public let height: CGFloat

    public var aspectRatio: CGFloat {
        guard height > 0 else { return 1.0 }
        return width / height
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        previewUrl: String,
        fullUrl: String,
        category: String = "Reactions",
        keywords: [String] = [],
        source: String = "Giphy",
        width: CGFloat = 200,
        height: CGFloat = 200
    ) {
        self.id = id
        self.title = title
        self.previewUrl = previewUrl
        self.fullUrl = fullUrl
        self.category = category
        self.keywords = keywords
        self.source = source
        self.width = width
        self.height = height
    }
}

public class GifService: ObservableObject {
    public static let shared = GifService()

    // Memory cache for downloaded GIF raw data
    private let memoryCache = NSCache<NSString, NSData>()

    // Disk cache directory
    private let cacheDirectory: URL

    // Giphy API Key (Tenor public APIs were discontinued)
    private let giphyApiKey = "sXpGFDGZs0Dv1mmNFvYaGUvYwKX0PWIh"

    // Custom GIF Shortcut persistence keys
    private let customGifMapKey = "customGifShortcutsMap"       // [shortcode: gifId]
    private let customGifCatalogKey = "customGifCatalogItems"   // [gifId: Data(GifItem)]

    // Categories matching Gboard reaction chips
    public static let reactionCategories: [String] = [
        "Trending",
        "Reactions",
        "Happy",
        "Love",
        "Dance",
        "Applause",
        "OMG",
        "Facepalm",
        "Sad",
        "Yes",
        "No",
        "Thinking",
        "Party",
        "Laugh",
        "Cat",
        "Dog",
        "Coffee",
        "Sleepy"
    ]

    // Curated catalog with verified HTTP 200 Giphy CDN assets for instant offline fallback
    public let curatedCatalog: [GifItem]

    private init() {
        memoryCache.countLimit = 250
        memoryCache.totalCostLimit = 150 * 1024 * 1024 // 150 MB

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        cacheDirectory = caches.appendingPathComponent("com.amitsarkar.Swiftmoji/GifCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)

        self.curatedCatalog = [
            // MARK: - 1. Trending & Pop Culture
            GifItem(
                id: "popcorn_michael",
                title: "Michael Jackson Popcorn",
                previewUrl: "https://media.giphy.com/media/pUeXcg80cO8I8/giphy.gif",
                fullUrl: "https://media.giphy.com/media/pUeXcg80cO8I8/giphy.gif",
                category: "Trending",
                keywords: ["popcorn", "eating", "drama", "watching", "entertained", "movie", "michael"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "leonardo_cheers",
                title: "Gatsby Cheers",
                previewUrl: "https://media.giphy.com/media/yziuK6WtDFMly/100w.gif",
                fullUrl: "https://media.giphy.com/media/yziuK6WtDFMly/giphy.gif",
                category: "Trending",
                keywords: ["cheers", "celebrate", "gatsby", "leonardo", "champagne", "toast", "congrats", "party"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "drake_approval",
                title: "Drake Hotline Bling Approval",
                previewUrl: "https://media.giphy.com/media/l41lFw057lAJQMwg0/giphy.gif",
                fullUrl: "https://media.giphy.com/media/l41lFw057lAJQMwg0/giphy.gif",
                category: "Trending",
                keywords: ["drake", "yes", "approve", "like", "agree", "correct", "good"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "spongebob_imagination",
                title: "Spongebob Rainbow Imagination",
                previewUrl: "https://media.giphy.com/media/BQUITFiYVtNte/giphy.gif",
                fullUrl: "https://media.giphy.com/media/BQUITFiYVtNte/giphy.gif",
                category: "Trending",
                keywords: ["spongebob", "rainbow", "imagination", "magic", "wonder", "creative"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "deal_with_it_dog",
                title: "Deal With It Shades",
                previewUrl: "https://media.giphy.com/media/ZIHPcum8vBonMjJSoM/100w.gif",
                fullUrl: "https://media.giphy.com/media/ZIHPcum8vBonMjJSoM/giphy.gif",
                category: "Trending",
                keywords: ["deal with it", "sunglasses", "shades", "cool", "boss", "swag", "legend"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 2. Reactions & Mind Blown
            GifItem(
                id: "mind_blown",
                title: "Mind Blown Galaxy Explosion",
                previewUrl: "https://media.giphy.com/media/26ufdipQqU2lhNA4g/giphy.gif",
                fullUrl: "https://media.giphy.com/media/26ufdipQqU2lhNA4g/giphy.gif",
                category: "Reactions",
                keywords: ["mindblown", "mind", "blown", "explosion", "shocked", "omg", "whoa", "galaxy"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "shaq_shimmy",
                title: "Shaq Shimmy Wiggle",
                previewUrl: "https://media.giphy.com/media/UO5elnTqo4vSg/giphy.gif",
                fullUrl: "https://media.giphy.com/media/UO5elnTqo4vSg/giphy.gif",
                category: "Reactions",
                keywords: ["shaq", "shimmy", "wiggle", "excited", "happy", "smile", "dance", "ready"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "dramatic_cupcake_dog",
                title: "Naughty Staring Dog",
                previewUrl: "https://media.giphy.com/media/vNTIkYpoAUb22FhsVr/100w.gif",
                fullUrl: "https://media.giphy.com/media/vNTIkYpoAUb22FhsVr/giphy.gif",
                category: "Reactions",
                keywords: ["dramatic", "stare", "dog", "shocked", "eyes", "reaction"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "homer_simpson_bush",
                title: "Homer Simpson Backs Into Bush",
                previewUrl: "https://media.giphy.com/media/jUwpNzg9IcyrK/giphy.gif",
                fullUrl: "https://media.giphy.com/media/jUwpNzg9IcyrK/giphy.gif",
                category: "Reactions",
                keywords: ["homer", "bush", "disappear", "awkward", "leaving", "bye", "fade", "hide"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "blinking_white_guy",
                title: "Excuse Me What Reaction",
                previewUrl: "https://media.giphy.com/media/RILsqUte1MME7TzQJ9/100w.gif",
                fullUrl: "https://media.giphy.com/media/RILsqUte1MME7TzQJ9/giphy.gif",
                category: "Reactions",
                keywords: ["blinking", "what", "excuse me", "confused", "huh", "reaction", "guy"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 3. Happy & Joy
            GifItem(
                id: "happy_minion",
                title: "Happy Minion Cheer",
                previewUrl: "https://media.giphy.com/media/11sBLVxNs7v6WA/giphy.gif",
                fullUrl: "https://media.giphy.com/media/11sBLVxNs7v6WA/giphy.gif",
                category: "Happy",
                keywords: ["happy", "minion", "yay", "excited", "cheer", "dance", "joy", "smile"],
                source: "Giphy", width: 200, height: 160
            ),
            GifItem(
                id: "kermit_yay",
                title: "Kermit Yay Flailing",
                previewUrl: "https://media.giphy.com/media/artj92V8o75VPL7AeQ/giphy.gif",
                fullUrl: "https://media.giphy.com/media/artj92V8o75VPL7AeQ/giphy.gif",
                category: "Happy",
                keywords: ["kermit", "yay", "excited", "flail", "arms", "celebrate", "happy", "muppets"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "excited_baby_fistpump",
                title: "Success Kid Fist Pump",
                previewUrl: "https://media.giphy.com/media/nXxOjZrbnbRxS/giphy.gif",
                fullUrl: "https://media.giphy.com/media/nXxOjZrbnbRxS/giphy.gif",
                category: "Happy",
                keywords: ["success", "fist pump", "yes", "win", "winner", "victory", "kid", "great"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "happy_dog_jump",
                title: "Happy So Excited Dog",
                previewUrl: "https://media.giphy.com/media/68EiDnj1VwLv1ZdALw/100w.gif",
                fullUrl: "https://media.giphy.com/media/68EiDnj1VwLv1ZdALw/giphy.gif",
                category: "Happy",
                keywords: ["dog", "happy", "jumping", "excited", "smile", "puppy", "joy"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 4. Dance & Party
            GifItem(
                id: "snoop_dance",
                title: "Snoop Dogg Dance",
                previewUrl: "https://media.giphy.com/media/10hO3rDNqqg2Xe/giphy.gif",
                fullUrl: "https://media.giphy.com/media/10hO3rDNqqg2Xe/giphy.gif",
                category: "Dance",
                keywords: ["dance", "dancing", "snoop", "groove", "music", "party", "vibing", "cool"],
                source: "Giphy", width: 200, height: 200
            ),
            GifItem(
                id: "happy_dance_carlton",
                title: "Carlton Dance",
                previewUrl: "https://media.giphy.com/media/pa37AAGzKXoek/giphy.gif",
                fullUrl: "https://media.giphy.com/media/pa37AAGzKXoek/giphy.gif",
                category: "Dance",
                keywords: ["dance", "carlton", "happy", "party", "celebration", "excited", "joy", "groove"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "party_parrot",
                title: "Cult of Party Parrot",
                previewUrl: "https://media.giphy.com/media/l3q2zVr6cu95nF6O4/100w.gif",
                fullUrl: "https://media.giphy.com/media/l3q2zVr6cu95nF6O4/giphy.gif",
                category: "Dance",
                keywords: ["party", "parrot", "dance", "rave", "fast", "disco", "club", "music"],
                source: "Giphy", width: 200, height: 200
            ),
            GifItem(
                id: "confetti_party",
                title: "Confetti Celebration",
                previewUrl: "https://media.giphy.com/media/26tOZ42Mg6pbTUPHW/giphy.gif",
                fullUrl: "https://media.giphy.com/media/26tOZ42Mg6pbTUPHW/giphy.gif",
                category: "Party",
                keywords: ["party", "celebration", "confetti", "birthday", "tada", "yay", "cheer", "winner"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "spiderman_dance",
                title: "Spiderman Street Dancing",
                previewUrl: "https://media.giphy.com/media/oW4csEbiMzVjq/giphy.gif",
                fullUrl: "https://media.giphy.com/media/oW4csEbiMzVjq/giphy.gif",
                category: "Dance",
                keywords: ["spiderman", "dance", "marvel", "groove", "funny", "hero", "music"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 5. Applause & Clapping
            GifItem(
                id: "standing_ovation_clap",
                title: "Standing Ovation Clap",
                previewUrl: "https://media.giphy.com/media/qIXVd1RoKGqlO/100w.gif",
                fullUrl: "https://media.giphy.com/media/qIXVd1RoKGqlO/giphy.gif",
                category: "Applause",
                keywords: ["applause", "clap", "clapping", "bravo", "great", "job", "congrats", "well done", "standing"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "friends_clapping",
                title: "Friends Audience Applause",
                previewUrl: "https://media.giphy.com/media/fnK0jeA8vIh2QLq3IZ/giphy.gif",
                fullUrl: "https://media.giphy.com/media/fnK0jeA8vIh2QLq3IZ/giphy.gif",
                category: "Applause",
                keywords: ["applause", "clap", "crowd", "cheering", "yay", "bravo", "friends"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 6. Love & Hearts
            GifItem(
                id: "love_hearts_cat",
                title: "Cat Heart Eyes",
                previewUrl: "https://media.giphy.com/media/MDJ9IbxxvDUQM/giphy.gif",
                fullUrl: "https://media.giphy.com/media/MDJ9IbxxvDUQM/giphy.gif",
                category: "Love",
                keywords: ["love", "heart", "cat", "cute", "adorable", "sweet", "hug", "kiss"],
                source: "Giphy", width: 200, height: 200
            ),
            GifItem(
                id: "love_blow_kiss",
                title: "Romantic Heart Love",
                previewUrl: "https://media.giphy.com/media/RgqPKxxLwfsty/100w.gif",
                fullUrl: "https://media.giphy.com/media/RgqPKxxLwfsty/giphy.gif",
                category: "Love",
                keywords: ["love", "heart", "hearts", "kiss", "valentine", "sweet", "crush", "hug"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "milk_mocha_hug",
                title: "Warm Bear Hug Love",
                previewUrl: "https://media.giphy.com/media/l4pTfx2qLszoacZRS/giphy.gif",
                fullUrl: "https://media.giphy.com/media/l4pTfx2qLszoacZRS/giphy.gif",
                category: "Love",
                keywords: ["hug", "love", "cuddle", "warm", "sweet", "cute", "affection", "couple"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 7. OMG & Shock
            GifItem(
                id: "shocked_cat",
                title: "Shocked Cat Face",
                previewUrl: "https://media.giphy.com/media/C9x8gX02SnMIoAClXA/giphy.gif",
                fullUrl: "https://media.giphy.com/media/C9x8gX02SnMIoAClXA/giphy.gif",
                category: "OMG",
                keywords: ["omg", "shocked", "cat", "gasp", "eyes", "surprised", "what", "wow"],
                source: "Giphy", width: 200, height: 200
            ),
            GifItem(
                id: "pikachu_shocked",
                title: "Surprised Pikachu",
                previewUrl: "https://media.giphy.com/media/6nWhy3ulBL7GSCvKw6/giphy.gif",
                fullUrl: "https://media.giphy.com/media/6nWhy3ulBL7GSCvKw6/giphy.gif",
                category: "OMG",
                keywords: ["pikachu", "pokemon", "shocked", "surprised", "open mouth", "omg", "meme"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "jaw_drop_genie",
                title: "Jaw Drop Shock",
                previewUrl: "https://media.giphy.com/media/nC1toglzIfNFC/100w.gif",
                fullUrl: "https://media.giphy.com/media/nC1toglzIfNFC/giphy.gif",
                category: "OMG",
                keywords: ["jaw drop", "shock", "omg", "gasp", "disbelief", "no way", "unreal"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 8. Facepalm & Disappointment
            GifItem(
                id: "picard_facepalm",
                title: "Captain Picard Facepalm",
                previewUrl: "https://media.giphy.com/media/XsUtdIeJ0MWMo/giphy.gif",
                fullUrl: "https://media.giphy.com/media/XsUtdIeJ0MWMo/giphy.gif",
                category: "Facepalm",
                keywords: ["facepalm", "picard", "star trek", "disappointed", "smh", "sigh", "fail", "no"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "robert_downey_eyeroll",
                title: "Robert Downey Jr Eye Roll",
                previewUrl: "https://media.giphy.com/media/qmfpjpAT2fJRK/giphy.gif",
                fullUrl: "https://media.giphy.com/media/qmfpjpAT2fJRK/giphy.gif",
                category: "Facepalm",
                keywords: ["eye roll", "annoyed", "smh", "iron man", "tony stark", "tired", "really"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 9. Thinking & Confused
            GifItem(
                id: "thinking_math",
                title: "Confused Thinking Math",
                previewUrl: "https://media.giphy.com/media/WRQBXSCnEFJIuxktnw/100w.gif",
                fullUrl: "https://media.giphy.com/media/WRQBXSCnEFJIuxktnw/giphy.gif",
                category: "Thinking",
                keywords: ["thinking", "math", "confused", "calculating", "wondering", "puzzle", "brain", "hmm"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "confused_travolta",
                title: "Confused Looking Around",
                previewUrl: "https://media.giphy.com/media/g01ZnwAUvutuK8GIQn/100w.gif",
                fullUrl: "https://media.giphy.com/media/g01ZnwAUvutuK8GIQn/giphy.gif",
                category: "Thinking",
                keywords: ["travolta", "confused", "where", "looking around", "lost", "what", "pulp fiction"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 10. Yes & Approved
            GifItem(
                id: "nod_yes_jack",
                title: "Jack Nicholson Nod",
                previewUrl: "https://media.giphy.com/media/10Jpr9KSaXLchW/giphy.gif",
                fullUrl: "https://media.giphy.com/media/10Jpr9KSaXLchW/giphy.gif",
                category: "Yes",
                keywords: ["yes", "agree", "nod", "nodding", "jack", "smile", "approved", "correct", "yep"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "nod_yes_dicaprio",
                title: "DiCaprio Nodding Point",
                previewUrl: "https://media.giphy.com/media/L3ERvA6jWCd0qO4NdX/giphy.gif",
                fullUrl: "https://media.giphy.com/media/L3ERvA6jWCd0qO4NdX/giphy.gif",
                category: "Yes",
                keywords: ["yes", "nod", "point", "that's it", "exactly", "correct", "agree"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "thumbsup_mood",
                title: "Thumbs Up Approved",
                previewUrl: "https://media.giphy.com/media/BYoRqTmcgzHcL9TCy1/100w.gif",
                fullUrl: "https://media.giphy.com/media/BYoRqTmcgzHcL9TCy1/giphy.gif",
                category: "Yes",
                keywords: ["thumbs up", "thumbsup", "good", "approved", "awesome", "yes", "like", "thank you"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 11. No & Refusal
            GifItem(
                id: "steve_carell_no",
                title: "Michael Scott NO GOD PLEASE NO",
                previewUrl: "https://media.giphy.com/media/vyTnNTrs3wqQ0UIvwE/giphy.gif",
                fullUrl: "https://media.giphy.com/media/vyTnNTrs3wqQ0UIvwE/giphy.gif",
                category: "No",
                keywords: ["no", "never", "refuse", "michael scott", "the office", "disagree", "screaming", "stop"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "finger_wag_no",
                title: "Point No Finger Wag",
                previewUrl: "https://media.giphy.com/media/T6LVZwuNIvKcrH0A8D/100w.gif",
                fullUrl: "https://media.giphy.com/media/T6LVZwuNIvKcrH0A8D/giphy.gif",
                category: "No",
                keywords: ["finger wag", "no", "denied", "block", "refuse", "stop", "nope"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "head_shake_dwight",
                title: "Dwight Schrute Head Shake",
                previewUrl: "https://media.giphy.com/media/hyyV7pnbE0FqLNBAzs/giphy.gif",
                fullUrl: "https://media.giphy.com/media/hyyV7pnbE0FqLNBAzs/giphy.gif",
                category: "No",
                keywords: ["dwight", "the office", "no", "shake head", "disagree", "refuse", "nope"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 12. Laugh & LOL
            GifItem(
                id: "laughing_ryan_gosling",
                title: "Giggle Laugh",
                previewUrl: "https://media.giphy.com/media/3oEjHAUOqG3lSS0f1C/giphy.gif",
                fullUrl: "https://media.giphy.com/media/3oEjHAUOqG3lSS0f1C/giphy.gif",
                category: "Laugh",
                keywords: ["laugh", "laughing", "haha", "lol", "rofl", "funny", "joke", "giggle", "smile"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "elmo_fire_laugh",
                title: "Elmo Rise In Flames",
                previewUrl: "https://media.giphy.com/media/11qCjC856PSmnm/100w.gif",
                fullUrl: "https://media.giphy.com/media/11qCjC856PSmnm/giphy.gif",
                category: "Laugh",
                keywords: ["elmo", "fire", "chaos", "laugh", "evil", "flames", "hilarious", "meme"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 13. Cats & Dogs
            GifItem(
                id: "cat_typing",
                title: "Cat Typing Coding",
                previewUrl: "https://media.giphy.com/media/JIX9t2j0ZTN9S/giphy.gif",
                fullUrl: "https://media.giphy.com/media/JIX9t2j0ZTN9S/giphy.gif",
                category: "Cat",
                keywords: ["cat", "typing", "working", "keyboard", "coding", "fast", "hacker", "computer"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "vibing_cat_headbang",
                title: "Vibing Cat Head Bobbing",
                previewUrl: "https://media.giphy.com/media/m8mlrU2BM8KoyZIilu/100w.gif",
                fullUrl: "https://media.giphy.com/media/m8mlrU2BM8KoyZIilu/giphy.gif",
                category: "Cat",
                keywords: ["cat", "vibing", "head bob", "music", "beat", "groove", "rhythm", "meme"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "doge_shibe",
                title: "Excited Dog Happy",
                previewUrl: "https://media.giphy.com/media/68EiDnj1VwLv1ZdALw/100w.gif",
                fullUrl: "https://media.giphy.com/media/68EiDnj1VwLv1ZdALw/giphy.gif",
                category: "Dog",
                keywords: ["dog", "doge", "excited", "happy", "cute", "shiba", "puppy", "fluffy"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 14. Coffee & Morning
            GifItem(
                id: "coffee_morning",
                title: "Pouring Hot Coffee",
                previewUrl: "https://media.giphy.com/media/3o7TKoWXm3okO1kgHC/giphy.gif",
                fullUrl: "https://media.giphy.com/media/3o7TKoWXm3okO1kgHC/giphy.gif",
                category: "Coffee",
                keywords: ["coffee", "morning", "caffeine", "cup", "tea", "wake up", "work", "drink"],
                source: "Giphy", width: 200, height: 150
            ),
            GifItem(
                id: "coffee_chug_cat",
                title: "Good Morning Cat Coffee",
                previewUrl: "https://media.giphy.com/media/GAtTF1kUyoMFx2QL7n/100w.gif",
                fullUrl: "https://media.giphy.com/media/GAtTF1kUyoMFx2QL7n/giphy.gif",
                category: "Coffee",
                keywords: ["coffee", "caffeine", "morning", "energy", "cat", "monday", "tired"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 15. Sad & Crying
            GifItem(
                id: "kermit_sad_window",
                title: "Kermit Staring At Rain",
                previewUrl: "https://media.giphy.com/media/OPU6wzx8JrHna/giphy.gif",
                fullUrl: "https://media.giphy.com/media/OPU6wzx8JrHna/giphy.gif",
                category: "Sad",
                keywords: ["sad", "crying", "kermit", "rain", "window", "heartbroken", "lonely", "tears"],
                source: "Giphy", width: 200, height: 150
            ),

            // MARK: - 16. Sleepy & Tired
            GifItem(
                id: "sleepy_cat_bed",
                title: "Cat Falling Asleep",
                previewUrl: "https://media.giphy.com/media/mguPrVJAnEHIY/giphy.gif",
                fullUrl: "https://media.giphy.com/media/mguPrVJAnEHIY/giphy.gif",
                category: "Sleepy",
                keywords: ["sleepy", "tired", "bed", "nap", "cat", "yawn", "exhausted", "night", "goodnight"],
                source: "Giphy", width: 200, height: 150
            )
        ]
    }

    // MARK: - Custom GIF Shortcode Management
    public func getCustomShortcodes(for gifId: String) -> [String] {
        let map = UserDefaults.standard.dictionary(forKey: customGifMapKey) as? [String: String] ?? [:]
        return map.filter { $0.value == gifId }.map { $0.key }.sorted()
    }

    public func addCustomGifShortcut(gif: GifItem, code: String) {
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanCode.isEmpty else { return }

        var map = UserDefaults.standard.dictionary(forKey: customGifMapKey) as? [String: String] ?? [:]
        map[cleanCode] = gif.id
        UserDefaults.standard.set(map, forKey: customGifMapKey)

        var catalog = UserDefaults.standard.dictionary(forKey: customGifCatalogKey) as? [String: Data] ?? [:]
        if let encoded = try? JSONEncoder().encode(gif) {
            catalog[gif.id] = encoded
            UserDefaults.standard.set(catalog, forKey: customGifCatalogKey)
        }

        if UserDefaults.standard.bool(forKey: "soundEffects") {
            NSSound(named: "Pop")?.play()
        }
    }

    public func removeCustomGifShortcut(gifId: String, code: String) {
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var map = UserDefaults.standard.dictionary(forKey: customGifMapKey) as? [String: String] ?? [:]
        if map[cleanCode] == gifId {
            map.removeValue(forKey: cleanCode)
            UserDefaults.standard.set(map, forKey: customGifMapKey)
        }
    }

    public func getCustomShortcutMatches(for query: String) -> [GifItem] {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanQuery.isEmpty else { return [] }

        let map = UserDefaults.standard.dictionary(forKey: customGifMapKey) as? [String: String] ?? [:]
        let catalog = UserDefaults.standard.dictionary(forKey: customGifCatalogKey) as? [String: Data] ?? [:]

        let matchedIds = map
            .filter { $0.key.contains(cleanQuery) }
            .sorted { a, b in
                let aPref = a.key.hasPrefix(cleanQuery)
                let bPref = b.key.hasPrefix(cleanQuery)
                if aPref != bPref { return aPref }
                return a.key < b.key
            }
            .map { $0.value }

        var results: [GifItem] = []
        for gifId in matchedIds {
            if results.contains(where: { $0.id == gifId }) { continue }
            if let data = catalog[gifId], let item = try? JSONDecoder().decode(GifItem.self, from: data) {
                results.append(item)
            } else if let curated = curatedCatalog.first(where: { $0.id == gifId }) {
                results.append(curated)
            }
        }
        return results
    }

    // MARK: - Fast Instant Suggestions for Floating Autocomplete HUD
    public func getQuickSuggestions(for query: String, limit: Int = 3) -> [GifItem] {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if cleanQuery.isEmpty {
            return Array(curatedCatalog.prefix(limit))
        }

        let matches = curatedCatalog.filter { item in
            if item.title.lowercased().contains(cleanQuery) { return true }
            if item.category.lowercased().contains(cleanQuery) { return true }
            return item.keywords.contains { $0.lowercased().contains(cleanQuery) || cleanQuery.contains($0.lowercased()) }
        }

        if !matches.isEmpty {
            return Array(matches.prefix(limit))
        }

        let prefixMatches = curatedCatalog.filter { item in
            item.keywords.contains { $0.lowercased().hasPrefix(cleanQuery) }
        }

        if !prefixMatches.isEmpty {
            return Array(prefixMatches.prefix(limit))
        }

        return []
    }

    // MARK: - Search & Trending Engine (Giphy GIFs & Stickers with Offline Fallback)
    public func searchGifs(
        query: String,
        category: String? = nil,
        provider: GifProvider = .all,
        completion: @escaping ([GifItem]) -> Void
    ) {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanQuery.isEmpty {
            if let cat = category, cat != "Trending" {
                searchWithFallback(term: cat, provider: provider) { [weak self] results in
                    if !results.isEmpty {
                        completion(results)
                    } else {
                        let catMatches = self?.curatedCatalog.filter { $0.category.lowercased() == cat.lowercased() } ?? []
                        completion(catMatches.isEmpty ? (self?.curatedCatalog ?? []) : catMatches)
                    }
                }
                return
            } else {
                fetchTrendingWithFallback(provider: provider, completion: completion)
                return
            }
        }

        searchWithFallback(term: cleanQuery, provider: provider) { [weak self] results in
            guard let self = self else { return }
            if !results.isEmpty {
                completion(results)
            } else {
                let local = self.curatedCatalog.filter { item in
                    item.title.lowercased().contains(cleanQuery.lowercased()) ||
                    item.category.lowercased().contains(cleanQuery.lowercased()) ||
                    item.keywords.contains { $0.lowercased().contains(cleanQuery.lowercased()) }
                }
                completion(local.isEmpty ? self.curatedCatalog : local)
            }
        }
    }

    private func searchWithFallback(
        term: String,
        provider: GifProvider,
        completion: @escaping ([GifItem]) -> Void
    ) {
        switch provider {
        case .gifs:
            searchGiphy(endpoint: "gifs", term: term, sourceLabel: "Giphy", completion: completion)
        case .stickers:
            searchGiphy(endpoint: "stickers", term: term, sourceLabel: "Sticker", completion: completion)
        case .all:
            // Query Giphy GIFs as primary fast path; fallback to Stickers if empty
            searchGiphy(endpoint: "gifs", term: term, sourceLabel: "Giphy") { [weak self] gifResults in
                if !gifResults.isEmpty {
                    completion(gifResults)
                } else {
                    self?.searchGiphy(endpoint: "stickers", term: term, sourceLabel: "Sticker", completion: completion)
                }
            }
        }
    }

    private func fetchTrendingWithFallback(
        provider: GifProvider,
        completion: @escaping ([GifItem]) -> Void
    ) {
        switch provider {
        case .gifs:
            fetchTrendingGiphy(endpoint: "gifs", sourceLabel: "Giphy") { [weak self] results in
                completion(results.isEmpty ? (self?.curatedCatalog ?? []) : results)
            }
        case .stickers:
            fetchTrendingGiphy(endpoint: "stickers", sourceLabel: "Sticker") { [weak self] results in
                completion(results.isEmpty ? (self?.curatedCatalog ?? []) : results)
            }
        case .all:
            fetchTrendingGiphy(endpoint: "gifs", sourceLabel: "Giphy") { [weak self] gifResults in
                if !gifResults.isEmpty {
                    completion(gifResults)
                } else {
                    self?.fetchTrendingGiphy(endpoint: "stickers", sourceLabel: "Sticker") { stickerResults in
                        completion(stickerResults.isEmpty ? (self?.curatedCatalog ?? []) : stickerResults)
                    }
                }
            }
        }
    }

    // MARK: - Giphy API Search & Trending
    private func searchGiphy(
        endpoint: String,
        term: String,
        sourceLabel: String,
        completion: @escaping ([GifItem]) -> Void
    ) {
        guard let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            completion([])
            return
        }

        let urlString = "https://api.giphy.com/v1/\(endpoint)/search?api_key=\(giphyApiKey)&q=\(encoded)&limit=30&rating=g"
        guard let url = URL(string: urlString) else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self, let data = data, error == nil else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            let items = self.parseGiphyResponse(data: data, defaultCategory: term.capitalized, sourceLabel: sourceLabel)
            DispatchQueue.main.async { completion(items) }
        }.resume()
    }

    private func fetchTrendingGiphy(
        endpoint: String,
        sourceLabel: String,
        completion: @escaping ([GifItem]) -> Void
    ) {
        let urlString = "https://api.giphy.com/v1/\(endpoint)/trending?api_key=\(giphyApiKey)&limit=30&rating=g"
        guard let url = URL(string: urlString) else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self, let data = data, error == nil else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            let items = self.parseGiphyResponse(data: data, defaultCategory: "Trending", sourceLabel: sourceLabel)
            DispatchQueue.main.async { completion(items) }
        }.resume()
    }

    private func parseGiphyResponse(data: Data, defaultCategory: String, sourceLabel: String) -> [GifItem] {
        var items: [GifItem] = []
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["data"] as? [[String: Any]] else {
            return []
        }

        for res in results {
            let id = res["id"] as? String ?? UUID().uuidString
            let title = res["title"] as? String ?? defaultCategory
            var previewUrl = ""
            var fullUrl = ""
            var width: CGFloat = 200
            var height: CGFloat = 150

            if let images = res["images"] as? [String: Any] {
                if let fixedWidth = images["fixed_width"] as? [String: Any],
                   let url = fixedWidth["url"] as? String {
                    previewUrl = url
                    if let wStr = fixedWidth["width"] as? String, let w = Double(wStr),
                       let hStr = fixedWidth["height"] as? String, let h = Double(hStr) {
                        width = CGFloat(w)
                        height = CGFloat(h)
                    }
                } else if let fixedWidthSmall = images["fixed_width_small"] as? [String: Any],
                          let url = fixedWidthSmall["url"] as? String {
                    previewUrl = url
                    if let wStr = fixedWidthSmall["width"] as? String, let w = Double(wStr),
                       let hStr = fixedWidthSmall["height"] as? String, let h = Double(hStr) {
                        width = CGFloat(w)
                        height = CGFloat(h)
                    }
                }
                if let original = images["original"] as? [String: Any],
                   let url = original["url"] as? String {
                    fullUrl = url
                }
            }

            if previewUrl.isEmpty { previewUrl = fullUrl }
            if fullUrl.isEmpty { fullUrl = previewUrl }

            if !previewUrl.isEmpty {
                items.append(GifItem(
                    id: "\(sourceLabel.lowercased())_\(id)",
                    title: title.isEmpty ? defaultCategory : title,
                    previewUrl: previewUrl,
                    fullUrl: fullUrl,
                    category: defaultCategory,
                    keywords: [defaultCategory.lowercased()],
                    source: sourceLabel,
                    width: width,
                    height: height
                ))
            }
        }
        return items
    }

    // MARK: - Download & Cache Helper (Deterministic SHA-256 disk key)
    private func stableCacheKey(for urlString: String) -> String {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public func fetchGifData(url: URL, completion: @escaping (Data?) -> Void) {
        let key = NSString(string: url.absoluteString)

        // 1. Memory cache check
        if let cached = memoryCache.object(forKey: key) {
            completion(cached as Data)
            return
        }

        // 2. Deterministic Disk cache check
        let diskFilename = stableCacheKey(for: url.absoluteString) + ".gif"
        let diskPath = cacheDirectory.appendingPathComponent(diskFilename)

        if let diskData = try? Data(contentsOf: diskPath) {
            memoryCache.setObject(diskData as NSData, forKey: key)
            completion(diskData)
            return
        }

        // 3. Network fetch
        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self,
                  let data = data,
                  !data.isEmpty,
                  error == nil,
                  (response as? HTTPURLResponse)?.statusCode ?? 200 < 400 else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            self.memoryCache.setObject(data as NSData, forKey: key)
            try? data.write(to: diskPath)

            DispatchQueue.main.async {
                completion(data)
            }
        }.resume()
    }

    // MARK: - Multi-Format macOS Clipboard Insertion
    public func copyGifToClipboard(item: GifItem, completion: @escaping (Bool) -> Void) {
        let targetUrlString = item.fullUrl.isEmpty ? item.previewUrl : item.fullUrl
        guard let url = URL(string: targetUrlString) else {
            completion(false)
            return
        }

        fetchGifData(url: url) { data in
            guard let gifData = data else {
                // Fallback: copy string URL
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(targetUrlString, forType: .string)
                completion(true)
                return
            }

            // 1. Write GIF data to a stable temp file for apps requiring file URLs (Slack, Telegram, Finder)
            let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            let safeId = item.id.replacingOccurrences(of: "/", with: "_")
            let tempFile = tempDir.appendingPathComponent("Swiftmoji_\(safeId).gif")
            try? gifData.write(to: tempFile)

            // 2. Populate ONE unified NSPasteboardItem with all standard macOS formats
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()

            let pbItem = NSPasteboardItem()
            pbItem.setData(gifData, forType: NSPasteboard.PasteboardType("com.compuserve.gif"))
            pbItem.setData(gifData, forType: NSPasteboard.PasteboardType("public.gif"))
            pbItem.setData(gifData, forType: NSPasteboard.PasteboardType("public.image"))
            pbItem.setString(tempFile.absoluteString, forType: .fileURL)
            pbItem.setString(targetUrlString, forType: .string)
            pbItem.setString(targetUrlString, forType: .URL)

            if let image = NSImage(data: gifData), let tiff = image.tiffRepresentation {
                pbItem.setData(tiff, forType: .tiff)
            }

            pasteboard.writeObjects([pbItem])

            // Track usage count
            let usageKey = "emojiUsageCount"
            var dict = UserDefaults.standard.dictionary(forKey: usageKey) as? [String: Int] ?? [:]
            dict[item.title] = (dict[item.title] ?? 0) + 1
            UserDefaults.standard.set(dict, forKey: usageKey)

            // Play sound effect if enabled
            if UserDefaults.standard.bool(forKey: "soundEffects") {
                NSSound(named: "Pop")?.play()
            }

            completion(true)
        }
    }

    // MARK: - Simulate Command + V Paste
    public func simulatePaste() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            let source = CGEventSource(stateID: .hidSystemState)
            let vKey: CGKeyCode = 9 // 'V' keycode on macOS
            let flags: CGEventFlags = [.maskCommand]

            if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true) {
                keyDown.flags = flags
                keyDown.post(tap: .cgSessionEventTap)
            }

            if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false) {
                keyUp.flags = flags
                keyUp.post(tap: .cgSessionEventTap)
            }
        }
    }
}
