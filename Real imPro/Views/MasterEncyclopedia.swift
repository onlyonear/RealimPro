//
//  MasterEncyclopedia.swift
//  Real imPro · 大师百科数据层（纯静态展示，不含任何生成逻辑）
//
//  左缘右滑「大师百科」：徽章网格 + 每位大师的详细生平。
//  事实来源：Wikipedia / Encyclopaedia Britannica / Library of Congress / 官方网站交叉核实，生卒零容错。
//  英文正文，专有名词不本地化；照片仅采用公有领域 / 开放许可图像，署名见 photoCredit。
//

import SwiftUI

// MARK: - 数据模型

struct LifeEvent: Identifiable {
    let id = UUID()
    let year: String
    let text: String
}

struct MasterEncyclopediaEntry: Identifiable {
    let id = UUID()
    let algorithm: ImproAlgorithmType
    let displayName: String
    let instrumentGroup: String?
    let avatarImageName: String       // 网格用现有圆形头像
    let photoImageName: String?      // 详情页真人高清照片；nil 表示无合规照片，回退圆形头像
    let photoCredit: String          // 照片来源与许可署名；无照片时为降级说明
    let lifespan: String
    let birthPlace: String
    let summary: String
    let timeline: [LifeEvent]
    let styleText: String
    let works: [String]
    let historyText: String
}

// MARK: - 百科目录

enum MasterEncyclopediaDirectory {

    static let entries: [MasterEncyclopediaEntry] = [
        charlieParker,
        cannonballAdderley,
        artPepper,
        jackieMcLean,
        vincentHerring,
        kennyGarrett,
        billEvans,
        budPowell,
        tommyFlanagan,
        kennyBarron,
        keithJarrett,
        redGarland,
        cedarWalton,
        joePass,
        wesMontgomery,
        patMartino,
        grantGreen,
        kennyBurrell,
        johnColtrane,
        wayneShorter,
        sonnyRollins,
        stanGetz,
        joeHenderson,
        dexterGordon,
        warneMarsh,
        oliverNelson,
        georgeColeman,
        jimmyHeath,
        wardellGray,
        bobBerg,
        daveLiebman,
        lesterYoung,
        joeLovano,
        richPerry,
        leeMorgan,
        freddieHubbard,
        artFarmer,
        woodyShaw,
        kennyDorham,
        royHargrove,
        blueMitchell,
        chetBaker,
        milesDavis,
        cliffordBrown,
        jjJohnson,
        bobBrookmeyer,
        billWatrous,
        gerryMulligan,
        tomHarrell,
        nickBrignola,
        dizzyGillespie,
        colemanHawkins
    ]

    static func entry(for algorithm: ImproAlgorithmType) -> MasterEncyclopediaEntry? {
        entries.first { $0.algorithm == algorithm }
    }

    // MARK: Charlie Parker

    private static var charlieParker: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .charlieParker,
            displayName: "Charlie Parker",
            instrumentGroup: "Alto Sax",
            avatarImageName: "CharlieParker",
            photoImageName: "CharlieParkerPhoto",
            photoCredit: "Photo: William P. Gottlieb, c. 1947. Library of Congress, William P. Gottlieb Collection. Dedicated to the public domain.",
            lifespan: "August 29, 1920 – March 12, 1955",
            birthPlace: "Kansas City, Kansas, U.S.",
            summary: "Charlie \"Bird\" Parker was an American alto saxophonist, composer and bandleader, and a principal architect of bebop. With dazzling technique and advanced harmony, he turned jazz from dance-band music into a virtuosic, modern art form and influenced virtually every jazz musician who followed him.",
            timeline: [
                LifeEvent(year: "1920", text: "Born Charles Parker Jr. on August 29 in Kansas City, Kansas. He grew up across the state line in Kansas City, Missouri, a thriving jazz town of all-night jam sessions."),
                LifeEvent(year: "1936", text: "Sat in at the Reno Club and faltered on Honeysuckle Rose; drummer Jo Jones famously tossed a cymbal at his feet. Humiliated, Parker resolved to master the instrument and practiced relentlessly, including a summer at the Lake of the Ozarks."),
                LifeEvent(year: "1937", text: "Joined pianist Jay McShann's band, his first major job, and began building a reputation in the Southwest. He had developed a heroin addiction around age 16, a struggle that shadowed the rest of his life."),
                LifeEvent(year: "1939", text: "Moved to New York City, where he washed dishes and explored the new music being forged at Harlem jam sessions, later including Minton's Playhouse."),
                LifeEvent(year: "1942–44", text: "Joined Earl Hines and then Billy Eckstine's big band alongside Dizzy Gillespie, and began leading his own small groups. The bebop language — fast tempos, altered chords and fresh melodies — took shape."),
                LifeEvent(year: "1945", text: "Made landmark recordings including KoKo and Billie's Bounce, and first recorded with a young Miles Davis. He and Gillespie took the new music to the West Coast."),
                LifeEvent(year: "1946–47", text: "After a breakdown in California he recovered and, back in New York, recorded masterpieces for Dial and Savoy and formed a celebrated quintet with Davis, Max Roach and Duke Jordan."),
                LifeEvent(year: "1949–50", text: "Toured Europe and recorded with strings, including the popular Just Friends, broadening his audience while continuing to lead small groups."),
                LifeEvent(year: "1953–54", text: "Years of addiction and club-owner resistance took their toll; gigs grew unstable, though his playing remained powerful, including a noted 1953 Massey Hall concert with Gillespie, Roach, Bud Powell and Charles Mingus."),
                LifeEvent(year: "1955", text: "Died on March 12 in New York City, aged 34, while staying with patron Baroness Pannonica de Koenigswarter. The coroner's report reportedly estimated his body as that of a man far older.")
            ],
            styleText: "Parker introduced a radical harmonic language, improvising on higher intervals of chords and adding rapid passing and altered chords, often over breakneck tempos. His phrasing crossed the bar line with unpredictable, blues-soaked rhythms and a sharp, penetrating alto tone. Where swing-era soloists ornamented the melody, Parker built entirely new melodic structures on the chord changes — the core method of modern jazz.",
            works: [
                "KoKo (1945)",
                "Billie's Bounce (1945)",
                "Ornithology (1946)",
                "Embraceable You (1946)",
                "Parker's Mood (1948)",
                "Just Friends (1949)",
                "Confirmation (1953)",
                "The Massey Hall concert (1953)"
            ],
            historyText: "Parker stands with Louis Armstrong as one of the two most influential figures in jazz. Bebop shifted the music's center from entertainment for dancers to serious listening and artistic expression, and his vocabulary became the foundation of hard bop, cool jazz and later modern styles. He was a posthumous Grammy winner in 1974, and his nickname \"Bird\" lives on in clubs, songs and the name \"Birdland.\""
        )
    }

    // MARK: Dizzy Gillespie

    private static var dizzyGillespie: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .dizzyGillespie,
            displayName: "Dizzy Gillespie",
            instrumentGroup: "Trumpet",
            avatarImageName: "DizzyGillespie",
            photoImageName: "DizzyGillespiePhoto",
            photoCredit: "Photo: William P. Gottlieb, c. June 1946. Library of Congress, William P. Gottlieb Collection. Dedicated to the public domain.",
            lifespan: "October 21, 1917 – January 6, 1993",
            birthPlace: "Cheraw, South Carolina, U.S.",
            summary: "John Birks \"Dizzy\" Gillespie was a trumpet virtuoso, bandleader, composer and educator, and — with Charlie Parker and Thelonious Monk — a father of bebop. He was also the leading pioneer of Afro-Cuban jazz, and his bent trumpet, beret, horn-rim glasses and joyful humor made him the public face of modern jazz.",
            timeline: [
                LifeEvent(year: "1917", text: "Born October 21 in Cheraw, South Carolina, the youngest of nine children. His father was a bricklayer and local bandleader, so instruments were always around the house."),
                LifeEvent(year: "1927–30", text: "Started piano at four; after his father died when he was ten, he taught himself trombone and trumpet by twelve, idolizing the brilliant trumpeter Roy Eldridge."),
                LifeEvent(year: "1935", text: "Moved to Philadelphia and then New York, working with Frank Fairfax and Teddy Hill, whose band gave him the nickname \"Dizzy\" for his clowning and eccentric style."),
                LifeEvent(year: "1937–41", text: "Toured Europe with Teddy Hill and joined Cab Calloway's orchestra. In 1941 an altercation led to his dismissal; by then he was already composing the seeds of bebop."),
                LifeEvent(year: "1942–44", text: "Played with Earl Hines and Billy Eckstine alongside Parker, and led small groups in Harlem clubs where the new music was developed with Monk, Kenny Clarke and others."),
                LifeEvent(year: "1945", text: "Co-led recordings with Parker and formed his first big band, helping translate bebop from jams to the stage. A Night in Tunisia and Groovin' High became early classics."),
                LifeEvent(year: "1947", text: "Introduced by Mario Bauzá to conga drummer Chano Pozo, he brought Afro-Cuban rhythms into the heart of jazz, producing Manteca and Tin Tin Deo."),
                LifeEvent(year: "1953", text: "After a party accident bent his trumpet bell upward, he liked the altered look and sound and adopted the iconic upturned horn permanently."),
                LifeEvent(year: "1956–64", text: "Led big bands and small groups on State Department tours, and mounted a playful 1964 \"campaign\" for president, performing standards such as Hello, Dolly! for wide audiences."),
                LifeEvent(year: "1979–93", text: "Published his autobiography To Be or Not to Bop in 1979 and later led the Grammy-winning United Nation Orchestra. He died on January 6, 1993, in Englewood, New Jersey, aged 75.")
            ],
            styleText: "Building on Roy Eldridge, Gillespie dramatically extended the trumpet's range and perfected a linear, harmonically daring style full of dramatic interval leaps and crackling articulation. His puffed cheeks and bent bell were famous, but behind the showmanship was a rigorous musician who codified bebop's complex chord substitutions and, through Afro-Cuban jazz, layered clave rhythms over modern harmony.",
            works: [
                "A Night in Tunisia (1942/1945)",
                "Groovin' High (1945)",
                "Salt Peanuts (1945)",
                "Manteca (1947)",
                "Tin Tin Deo (1947)",
                "Con Alma (1954)",
                "To Be or Not to Bop, autobiography (1979)"
            ],
            historyText: "Gillespie was both a revolutionary and a great popularizer. He helped invent bebop and almost single-handedly founded Afro-Cuban jazz, while his big bands and educational work spread the music worldwide. Through his bands passed generations of players, and his composition A Night in Tunisia remains one of the most recognized themes in jazz."
        )
    }

    // MARK: Coleman Hawkins

    private static var colemanHawkins: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .colemanHawkins,
            displayName: "Coleman Hawkins",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "ColemanHawkins",
            photoImageName: "ColemanHawkinsPhoto",
            photoCredit: "Photo: William P. Gottlieb, c. September 1946. Library of Congress, William P. Gottlieb Collection. Dedicated to the public domain.",
            lifespan: "November 21, 1904 – May 19, 1969",
            birthPlace: "St. Joseph, Missouri, U.S.",
            summary: "Coleman \"Hawk\" Hawkins was the first great jazz tenor saxophonist, the man who established the tenor as a leading solo instrument. His 1939 recording of Body and Soul is a landmark of jazz, and unusually for a founder of the swing era, he embraced the bebop revolution and played with its younger masters.",
            timeline: [
                LifeEvent(year: "1904", text: "Born Coleman Randolph Hawkins on November 21 in St. Joseph, Missouri. His mother, a pianist and organist, gave him early music lessons."),
                LifeEvent(year: "1909–13", text: "Studied piano at five, cello at seven, and took up the saxophone at nine, receiving a solid classical grounding in Topeka, Kansas."),
                LifeEvent(year: "1921–22", text: "Joined singer Mamie Smith's Jazz Hounds as a teenager, billed as \"Saxophone Boy,\" and made his recording debut in May 1922."),
                LifeEvent(year: "1923–34", text: "Became the star soloist of Fletcher Henderson's orchestra in New York. Over a decade he essentially defined the role — and the rich, vibrato-driven sound — of the jazz tenor saxophone."),
                LifeEvent(year: "1934–39", text: "Sailed for what was meant to be a short European visit and stayed five years, recording with Django Reinhardt and Benny Carter and finding wide acclaim in London, Paris and the Netherlands."),
                LifeEvent(year: "1939", text: "Returned to New York and, on October 11, recorded Body and Soul. The record became a sensation and a model for the extended jazz solo."),
                LifeEvent(year: "1944", text: "Embraced the new bebop movement, leading sessions with modern musicians including Thelonious Monk and Dizzy Gillespie, and recording the early The Man I Love session."),
                LifeEvent(year: "1945–57", text: "Continued to record prolifically in swing and bop settings, toured widely, and took part in the 1957 classic Thelonious Monk Monk's Music sessions with John Coltrane."),
                LifeEvent(year: "1960s", text: "Recorded with Duke Ellington and many admirers, and remained a commanding presence despite declining health and heavy drinking."),
                LifeEvent(year: "1969", text: "Died of pneumonia on May 19 in New York City, aged 64, and was buried in Woodlawn Cemetery in the Bronx.")
            ],
            styleText: "Hawkins developed a powerful, arpeggio-based style, spinning a tune through the chords with a big, breathy, heavily vibrato tone. Rather than imitate the clarinet techniques common on early saxophone, he built a method tailored to the horn itself. His harmonic sophistication let him move naturally into bebop, where his improvisations grew even more advanced while retaining his signature warmth.",
            works: [
                "Body and Soul (1939)",
                "The Man I Love (1944)",
                "Rainbow Mist (1944)",
                "Picasso (1948)",
                "Thelonious Monk Monk's Music (1957)",
                "Duke Ellington Meets Coleman Hawkins (1962)"
            ],
            historyText: "Before Hawkins the tenor saxophone was largely a novelty; after him it was one of jazz's central voices. He influenced a direct line of great tenors from Chu Berry and Ben Webster to Don Byas and, indirectly, John Coltrane. His open-minded embrace of bebop made him a rare bridge spanning the entire arc from early jazz and swing to modern jazz."
        )
    }

    // MARK: Cannonball Adderley

    private static var cannonballAdderley: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .cannonballAdderley,
            displayName: "Cannonball Adderley",
            instrumentGroup: "Alto Sax",
            avatarImageName: "CannonballAdderley",
            photoImageName: "CannonballAdderleyPhoto",
            photoCredit: "Photo: unknown photographer, 1966 press photo. Public domain via Wikimedia Commons.",
            lifespan: "September 15, 1928 – August 8, 1975",
            birthPlace: "Tampa, Florida, U.S.",
            summary: "Julian Edwin \"Cannonball\" Adderley was an alto saxophonist, bandleader and composer whose warm, blues-soaked, gospel-tinged playing made him a defining voice of hard bop and soul jazz. He reached a wide audience both as a featured soloist on Miles Davis' Kind of Blue and through his own popular hits, often working alongside his brother, cornetist Nat Adderley.",
            timeline: [
                LifeEvent(year: "1928", text: "Born September 15 in Tampa, Florida. He and his brother Nat grew up in a musical family and played together from boyhood; the nickname \"Cannonball\" came from schoolmates' joking \"cannibal\" for his large appetite."),
                LifeEvent(year: "1948–55", text: "Studied music at Florida A&M and worked as a high school band director, leading local groups before moving to New York in 1955."),
                LifeEvent(year: "1955", text: "Sat in at the Café Bohemia on his first night in New York and caused a sensation, quickly being hailed as the heir to Charlie Parker and joining the Oscar Pettiford group."),
                LifeEvent(year: "1957–59", text: "Joined the Miles Davis Sextet, recording Milestones and the landmark Kind of Blue, while also leading his own sessions including Somethin' Else."),
                LifeEvent(year: "1959", text: "Formed a quintet with Nat Adderley that became one of the most popular soul-jazz groups of the era, blending hard bop with the blues and church music of their Florida roots."),
                LifeEvent(year: "1960–63", text: "Scored with tunes such as This Here, Work Song, Sack O' Woe and African Waltz, and helped define the soul-jazz movement that would influence later R&B and funk."),
                LifeEvent(year: "1966", text: "The infectious Mercy, Mercy, Mercy became a major crossover hit and one of the best-known instrumental jazz records of the decade."),
                LifeEvent(year: "1970s", text: "Continued touring and recording, exploring electric and fusion styles and taking an enthusiastic role in jazz education."),
                LifeEvent(year: "1975", text: "Died of a stroke on August 8 in Gary, Indiana, aged 46, at the height of a long and successful career.")
            ],
            styleText: "Adderley had a big, rounded, singing alto tone and a driving, rhythmic delivery rooted in the blues and gospel. Where Parker's bebop was fast and angular, Cannonball played with warmth and earthy soul, using soulful phrasing and call-and-response figures. He could burn on up-tempo bop but was equally loved for melodic, grooving themes that made sophisticated jazz feel accessible.",
            works: [
                "Somethin' Else (1958)",
                "This Here (1959)",
                "Work Song (1960)",
                "Sack O' Woe (1960)",
                "Mercy, Mercy, Mercy (1966)",
                "Why Am I Treated So Bad! (1967)",
                "Miles Davis, Kind of Blue (1959)"
            ],
            historyText: "Cannonball Adderley was the great popularizer of soul jazz, bridging hard bop and the groove-based music that fed into funk and fusion. His membership in the Miles Davis band placed him on one of the best-selling jazz albums ever made, while his own groups brought jazz to broad new audiences. His emphasis on blues, gospel and audience-friendly grooves widened the emotional range of modern jazz."
        )
    }

    // MARK: Art Pepper

    private static var artPepper: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .artPepper,
            displayName: "Art Pepper",
            instrumentGroup: "Alto Sax",
            avatarImageName: "ArtPepper",
            photoImageName: "ArtPepperPhoto",
            photoCredit: "Photo: Mind Meal, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "September 1, 1925 – June 15, 1982",
            birthPlace: "Gardena, California, U.S.",
            summary: "Art Pepper was an alto saxophonist and clarinetist whose pure, bright, intensely emotional tone made him a leading voice of West Coast cool jazz. His life was repeatedly interrupted by addiction and long prison terms, but after a dramatic comeback in the 1970s he produced some of his most powerful music and a celebrated autobiography, Straight Life.",
            timeline: [
                LifeEvent(year: "1925", text: "Born Arthur Edward Pepper Jr. on September 1 in Gardena, California. He showed early musical talent and was playing professionally while still in his teens."),
                LifeEvent(year: "1943–46", text: "Served in the Army, then joined the Stan Kenton Orchestra, with whom he rose to prominence during the height of the West Coast jazz scene."),
                LifeEvent(year: "1950s", text: "Established himself as a leading cool-jazz altoist, admired for his lyrical tone and fluid phrasing on records such as Art Pepper Meets the Rhythm Section and Modern Art."),
                LifeEvent(year: "1957", text: "Art Pepper Meets the Rhythm Section, recorded with Miles Davis' celebrated rhythm section, became a landmark West Coast jazz album."),
                LifeEvent(year: "1960s", text: "Heroin addiction led to repeated arrests and long prison sentences, including time in San Quentin, largely removing him from the music scene for years."),
                LifeEvent(year: "1979", text: "Published the raw, acclaimed autobiography Straight Life and began a major comeback, recording prolifically with a harder, more intense style."),
                LifeEvent(year: "1979–82", text: "Made a series of strong late albums including Winter Moon and the Thursday Night at the Village Vanguard sessions, re-establishing himself as a major figure."),
                LifeEvent(year: "1982", text: "Died of a stroke on June 15 in Los Angeles, aged 56, shortly after completing some of the finest recordings of his career.")
            ],
            styleText: "Pepper's early style was cool and lyrical with a clear, singing alto tone influenced by Charlie Parker yet distinctly Californian in its lightness. His later playing grew rawer, more urgent and rhythmically sharper, carrying the weight and emotion of his troubled life. He used broken phrases, off-center accents and a wide vibrato at times, creating music of striking vulnerability and honesty.",
            works: [
                "Art Pepper Meets the Rhythm Section (1957)",
                "Modern Art (1957)",
                "Straight Life (1957/1979 autobiography)",
                "Winter Moon (1980)",
                "Thursday Night at the Village Vanguard (1977)",
                "No Limit (1977)"
            ],
            historyText: "Art Pepper personified both the polished elegance of West Coast cool jazz and the turbulent personal cost behind much of mid-century jazz. His acclaimed comeback proved that his artistry deepened rather than faded after prison, and his autobiography remains one of the most vivid memoirs in jazz literature. He is remembered as one of the finest alto saxophonists after Parker."
        )
    }

    // MARK: Jackie McLean

    private static var jackieMcLean: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .jackieMcLean,
            displayName: "Jackie McLean",
            instrumentGroup: "Alto Sax",
            avatarImageName: "JackieMcLean",
            photoImageName: "JackieMcLeanPhoto",
            photoCredit: "Photo: Brian McMillen, licensed CC BY-SA 3.0 via Wikimedia Commons.",
            lifespan: "May 17, 1931 – March 31, 2006",
            birthPlace: "New York City, New York, U.S.",
            summary: "Jackie McLean was an alto saxophonist, composer and educator whose sharp, biting, angular sound carried him from hard bop into the avant-garde. A teenage disciple of Charlie Parker, he became a major Blue Note artist and later a revered teacher who founded the Jackie McLean Institute, inspiring generations of musicians.",
            timeline: [
                LifeEvent(year: "1931", text: "Born John Lenwood McLean on May 17 in Harlem, New York. He grew up surrounded by jazz and took up the alto as a boy, idolizing Charlie Parker."),
                LifeEvent(year: "1951", text: "While still a teenager he recorded Dig with Miles Davis and Sonny Rollins, an early hard bop landmark that brought him wide attention."),
                LifeEvent(year: "1952–58", text: "Worked with Charles Mingus and Art Blakey and led his own sessions, developing a more intense, biting personal sound."),
                LifeEvent(year: "1959–67", text: "Began a long, productive relationship with Blue Note, recording a string of significant albums as his music moved toward freer, more adventurous forms."),
                LifeEvent(year: "1962", text: "Let Freedom Ring became a turning point, blending hard bop with avant-garde energy and showcasing his increasingly raw, passionate playing."),
                LifeEvent(year: "1963–66", text: "Made innovative records including One Step Beyond and Destination... Out!, exploring open forms and unusual instrumentation."),
                LifeEvent(year: "1970", text: "Joined the faculty of the Hartt School and founded the Jackie McLean Institute, becoming one of jazz's most influential educators."),
                LifeEvent(year: "2001", text: "Named an NEA Jazz Master in recognition of his lifetime of performing and teaching."),
                LifeEvent(year: "2006", text: "Died on March 31 in Hartford, Connecticut, aged 74, leaving a legacy as both a bold innovator and a dedicated mentor.")
            ],
            styleText: "McLean began with a Parker-inspired bebop vocabulary but developed a distinctive sharp, slightly sharp-edged, wailing alto tone full of angular phrasing and emotional intensity. As he embraced the avant-garde, he used open harmony and freer structures while keeping a strong blues foundation. His sound was instantly recognizable — urgent, passionate and unsentimental.",
            works: [
                "Dig, with Miles Davis (1951)",
                "A Fickle Sonance (1961)",
                "Let Freedom Ring (1962)",
                "One Step Beyond (1963)",
                "Destination... Out! (1964)",
                "Right Now! (1965)"
            ],
            historyText: "Jackie McLean was a key bridge between hard bop and the 1960s avant-garde, showing how a rooted bebop player could embrace free jazz without abandoning the blues. His second career as an educator shaped the way jazz is taught at the university level. He remains one of the most distinctive and influential alto saxophonists in modern jazz."
        )
    }

    // MARK: Vincent Herring

    private static var vincentHerring: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .vincentHerring,
            displayName: "Vincent Herring",
            instrumentGroup: "Alto Sax",
            avatarImageName: "VincentHerring",
            photoImageName: "VincentHerringPhoto",
            photoCredit: "Photo: Professor Bop, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "November 19, 1964 – present",
            birthPlace: "Hopkinsville, Kentucky, U.S.",
            summary: "Vincent Herring is an alto saxophonist and composer whose fiery, soulful, deep-blues playing carries forward the Cannonball Adderley tradition. After nine years in Nat Adderley's band, he became a respected hard bop leader and a Grammy-winning member of the Mingus Big Band, known for his robust tone and swinging, expressive lines.",
            timeline: [
                LifeEvent(year: "1964", text: "Born November 19 in Hopkinsville, Kentucky, and raised in California, where he began playing the saxophone in his youth."),
                LifeEvent(year: "1980s", text: "Developed a strong, soulful alto style rooted in Cannonball Adderley and Charlie Parker, working his way onto the New York jazz scene."),
                LifeEvent(year: "1980s–90s", text: "Spent nine years as a key member of Nat Adderley's group, deepening his connection to the Adderley soul-jazz legacy."),
                LifeEvent(year: "1990s", text: "Began recording as a leader with a series of well-received hard bop albums and became a frequent sideman with major groups."),
                LifeEvent(year: "2000s", text: "Joined the Mingus Big Band, with whom he won a Grammy, and continued releasing albums showcasing his fiery, blues-driven playing."),
                LifeEvent(year: "2010s–present", text: "Maintains an active international career as a leader and educator, carrying the hard bop and soul-jazz tradition into the 21st century.")
            ],
            styleText: "Herring plays with a big, full alto tone and a driving, blues-soaked approach clearly in the Cannonball Adderley lineage. His lines are energetic and swinging, with strong gospel feeling and confident phrasing. He balances technical command with warmth and soul, keeping the classic hard bop language alive and vital.",
            works: [
                "Evidence (1990)",
                "Secret Love (1993)",
                "All Too Real (2003)",
                "Ends and Means (2005)",
                "Morning Star (2010)",
                "The Uptown Shuffle (2014)"
            ],
            historyText: "Vincent Herring is a leading contemporary guardian of the hard bop and soul-jazz alto tradition, directly connecting today's scene to the Adderley brothers through his long tenure with Nat Adderley. His Grammy-winning work and steady output as a leader demonstrate the continued vitality of straight-ahead jazz in the modern era."
        )
    }

    // MARK: Kenny Garrett

    private static var kennyGarrett: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .kennyGarrett,
            displayName: "Kenny Garrett",
            instrumentGroup: "Alto Sax",
            avatarImageName: "KennyGarrett",
            photoImageName: "KennyGarrettPhoto",
            photoCredit: "Photo: Jens Vajen, licensed CC BY-SA 4.0 via Wikimedia Commons.",
            lifespan: "October 9, 1960 – present",
            birthPlace: "Detroit, Michigan, U.S.",
            summary: "Kenny Garrett is an alto and soprano saxophonist, composer and bandleader whose elastic, aggressive, groove-driven playing blends hard bop with gospel, soul and the music of Asia and Africa. A veteran of Miles Davis' late band, he is one of the most influential alto saxophonists of his generation and an NEA Jazz Master.",
            timeline: [
                LifeEvent(year: "1960", text: "Born October 9 in Detroit, Michigan, a city with a rich jazz and soul heritage. He took up the alto young and developed quickly."),
                LifeEvent(year: "1978", text: "Moved to New York and joined the Duke Ellington Orchestra (then led by Mercer Ellington), gaining early big-band experience."),
                LifeEvent(year: "1984–86", text: "Worked with Art Blakey's Jazz Messengers and Freddie Hubbard, establishing his hard bop credentials."),
                LifeEvent(year: "1986–91", text: "Joined Miles Davis' final band, where his sharp, energetic alto and electric groove sensibility reached a worldwide audience."),
                LifeEvent(year: "1990s", text: "Built a strong solo career with albums such as Black Hope and Songbook, developing a distinctive blend of bop, funk and world rhythms."),
                LifeEvent(year: "1996", text: "Pursuance, his tribute to John Coltrane, and the African-influenced Songbook showcased his range and growing compositional voice."),
                LifeEvent(year: "2006", text: "Beyond the Wall drew on Chinese music and philosophy, reflecting his deep interest in Asian cultures and spirituality."),
                LifeEvent(year: "2012", text: "Seeds from the Underground earned Grammy nominations and wide acclaim for its melodic, groove-rich original music."),
                LifeEvent(year: "2023", text: "Named an NEA Jazz Master, confirming his standing as one of the major alto saxophonists of the modern era.")
            ],
            styleText: "Garrett combines a piercing, vocal-like alto tone with highly elastic phrasing, shifting between rapid bop lines and long, chant-like melodies over strong grooves. He draws on gospel call-and-response, African and Asian scales and electric funk while keeping a deep blues core. His playing is intense and physical, often building hypnotic, rhythmic vamps with his band.",
            works: [
                "Prisoner of Love (1989)",
                "Black Hope (1992)",
                "Songbook (1997)",
                "Pursuance: The Music of John Coltrane (1996)",
                "Beyond the Wall (2006)",
                "Seeds from the Underground (2012)",
                "Do Your Dance! (2016)"
            ],
            historyText: "Kenny Garrett extended the bebop alto tradition into new global and groove-based territory, carrying the influence of Parker and Coltrane through his time with Miles Davis and into his own acclaimed bands. As an NEA Jazz Master and a powerful live performer, he has shaped the sound of contemporary jazz and inspired a generation of saxophonists."
        )
    }

    // MARK: Bill Evans

    private static var billEvans: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .billEvans,
            displayName: "Bill Evans",
            instrumentGroup: "Piano",
            avatarImageName: "BillEvans",
            photoImageName: "BillEvansPhoto",
            photoCredit: "Photo: Steve Schapiro, 1961 publicity. Public domain via Wikimedia Commons.",
            lifespan: "August 16, 1929 – September 15, 1980",
            birthPlace: "Plainfield, New Jersey, U.S.",
            summary: "Bill Evans was a pianist and composer whose impressionist harmonies, lush block chords and singing, lyrical lines transformed jazz piano and the piano trio. A central figure of modal jazz through his work on Miles Davis' Kind of Blue, he created some of the most influential and best-loved trio recordings in jazz.",
            timeline: [
                LifeEvent(year: "1929", text: "Born William John Evans on August 16 in Plainfield, New Jersey. He received rigorous classical training and was an accomplished pianist before discovering jazz."),
                LifeEvent(year: "1950s", text: "Worked in New York groups and led his first sessions, developing a personal harmonic language influenced by impressionist composers and bebop."),
                LifeEvent(year: "1958", text: "Joined the Miles Davis Sextet, where his modal and harmonic ideas were crucial to the landmark album Kind of Blue."),
                LifeEvent(year: "1959", text: "Recorded Portrait in Jazz with a new trio featuring Scott LaFaro and Paul Motian, beginning his revolution of the piano trio as an equal, interactive conversation."),
                LifeEvent(year: "1961", text: "The trio's Sunday at the Village Vanguard and Waltz for Debby, recorded shortly before LaFaro's death, became defining jazz trio records."),
                LifeEvent(year: "1960s–70s", text: "Led a long series of acclaimed trios and duos, won multiple Grammys and refined his introspective, harmonically rich style despite personal struggles."),
                LifeEvent(year: "1978–79", text: "Recorded the celebrated duet albums Undercurrent and Affinity and the final trio sessions with Marc Johnson and Joe LaBarbera."),
                LifeEvent(year: "1980", text: "Died on September 15 in New York City, aged 51, leaving one of the most influential bodies of work in modern jazz piano.")
            ],
            styleText: "Evans used extended, impressionist harmonies and delicate block chords, often spelling chords with closely spaced voicings and subtle pedaling. His touch was light and singing, and his trios worked as true three-way conversations, with the bass and drums given equal melodic roles. He favored modal vamps and introspective tempos, building beauty through nuance and interplay rather than virtuosic display.",
            works: [
                "Portrait in Jazz (1959)",
                "Sunday at the Village Vanguard (1961)",
                "Waltz for Debby (1961)",
                "How My Heart Sings! (1962)",
                "Undercurrent, with Jim Hall (1962)",
                "Miles Davis, Kind of Blue (1959)"
            ],
            historyText: "Bill Evans reshaped the sound of jazz piano and the very concept of the trio, replacing rhythmic accompaniment with democratic interplay. His harmonic vocabulary and modal approach influenced countless pianists and horn players, and his Village Vanguard recordings remain benchmarks of lyrical, introspective jazz. He is one of the most studied and imitated pianists in the music's history."
        )
    }

    // MARK: Bud Powell

    private static var budPowell: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .budPowell,
            displayName: "Bud Powell",
            instrumentGroup: "Piano",
            avatarImageName: "BudPowell",
            photoImageName: "BudPowellPhoto",
            photoCredit: "Photo: unknown photographer, c. 1960. Licensed CC BY 4.0 via Wikimedia Commons.",
            lifespan: "September 27, 1924 – July 31, 1966",
            birthPlace: "New York City, New York, U.S.",
            summary: "Earl \"Bud\" Powell was the pianist who translated Charlie Parker's bebop revolution to the piano, earning the name \"the Charlie Parker of the piano.\" His fast, horn-like right-hand lines and streamlined comping defined the modern jazz piano style, and his compositions remain core bebop repertoire despite a life marked by illness and hardship.",
            timeline: [
                LifeEvent(year: "1924", text: "Born Earl Rudolph Powell on September 27 in Harlem, New York. A gifted child, he began playing young and developed a strong classical technique."),
                LifeEvent(year: "early 1940s", text: "Joined the Harlem jazz scene and the circle around Thelonious Monk, absorbing the new bebop language at after-hours jam sessions."),
                LifeEvent(year: "1945", text: "A severe beating during an arrest left him with lasting neurological and emotional problems, beginning a lifelong cycle of institutionalization and impaired health."),
                LifeEvent(year: "1947–50", text: "Made his greatest recordings, including Bouncing with Bud, Tempus Fugue-It, Un Poco Loco and Dance of the Infidels, defining bebop piano."),
                LifeEvent(year: "1950s", text: "Continued recording between periods of illness and hospital care, with his brilliant but sometimes uneven later sessions."),
                LifeEvent(year: "1959", text: "Moved to Paris, joining a community of expatriate jazz musicians and enjoying a productive, calmer period, including the album The Scene Changes."),
                LifeEvent(year: "1964", text: "Returned to New York in declining health and gave some final, poignant performances."),
                LifeEvent(year: "1966", text: "Died on July 31 in New York City, aged 41, leaving a foundational legacy for all modern jazz pianists.")
            ],
            styleText: "Powell transferred Parker's rapid, linear bebop phrasing to the right hand, playing long, horn-like melodic runs with crisp articulation. He simplified the left hand to sparse, syncopated chords rather than the busy stride of earlier pianists, freeing the right hand to soar. His tempo, harmonic substitutions and voicings became the template for hard bop and beyond.",
            works: [
                "Bouncing with Bud (1949)",
                "Tempus Fugue-It (1949)",
                "Un Poco Loco (1951)",
                "Dance of the Infidels (1949)",
                "Hallucinations (1951)",
                "The Scene Changes (1959)",
                "Jazz Giant (1950)"
            ],
            historyText: "Bud Powell was the founding father of modern jazz piano, establishing the bebop approach that nearly every later pianist built on. His technical and harmonic innovations, and enduring compositions, made him as pivotal to the piano as Parker was to the saxophone. Despite his suffering, his best recordings remain cornerstones of the bebop repertoire."
        )
    }

    // MARK: Tommy Flanagan

    private static var tommyFlanagan: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .tommyFlanagan,
            displayName: "Tommy Flanagan",
            instrumentGroup: "Piano",
            avatarImageName: "TommyFlanagan",
            photoImageName: "TommyFlanaganPhoto",
            photoCredit: "Photo: licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "March 16, 1930 – November 16, 2001",
            birthPlace: "Detroit, Michigan, U.S.",
            summary: "Tommy Flanagan was a pianist of exceptional elegance, refinement and taste, admired both as a sideman on landmark albums and as one of the finest trio leaders in jazz. Long associated with Ella Fitzgerald, he brought a warm, precise touch and subtle harmonic intelligence to everything he played.",
            timeline: [
                LifeEvent(year: "1930", text: "Born Thomas Lee Flanagan on March 16 in Detroit, a city that produced a remarkable generation of jazz pianists."),
                LifeEvent(year: "1940s", text: "Developed in the lively Detroit jazz scene, working with local musicians and building a refined, swinging style."),
                LifeEvent(year: "1956", text: "Moved to New York and was soon recording historic sessions, including Sonny Rollins' Saxophone Colossus and John Coltrane's Giant Steps."),
                LifeEvent(year: "1950s–60s", text: "Became one of the most in-demand pianists in jazz, accompanying major leaders with his sensitive, selfless comping."),
                LifeEvent(year: "1962–65", text: "First joined Ella Fitzgerald, beginning a long relationship that later saw him serve as her musical director."),
                LifeEvent(year: "1970s", text: "After a heart attack he refocused on his own trio, launching a celebrated series of elegant recordings as a leader."),
                LifeEvent(year: "1980s–90s", text: "Released acclaimed albums such as Jazz Poet and Beyond the Blue Bird and toured worldwide with his refined trio."),
                LifeEvent(year: "2001", text: "Died on November 16 in New York City, aged 71, widely honored as a master of taste and understated eloquence.")
            ],
            styleText: "Flanagan played with a light, precise touch and a finely developed sense of harmony and swing. His style was lyrical and unflashy, with clean lines, subtle block chords and impeccable timing that served the song rather than the ego. As an accompanist he was quietly brilliant, and his trios displayed graceful, conversational interplay.",
            works: [
                "Overseas (1957)",
                "Jazz Poet (1989)",
                "Beyond the Blue Bird (1990)",
                "Sunset and the Mockingbird (1998)",
                "Sonny Rollins, Saxophone Colossus (1956)",
                "John Coltrane, Giant Steps (1959)"
            ],
            historyText: "Tommy Flanagan represented the ideal of tasteful, swinging musicianship across a career that placed him on many of the most important jazz recordings of the modern era. His late trio work confirmed his own stature as a major pianist, and his elegant, selfless artistry made him a musician's musician, deeply respected by peers and successors."
        )
    }

    // MARK: Kenny Barron

    private static var kennyBarron: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .kennyBarron,
            displayName: "Kenny Barron",
            instrumentGroup: "Piano",
            avatarImageName: "KennyBarron",
            photoImageName: "KennyBarronPhoto",
            photoCredit: "Photo: Tore Sætre, licensed CC BY-SA 4.0 via Wikimedia Commons.",
            lifespan: "June 9, 1943 – present",
            birthPlace: "Philadelphia, Pennsylvania, U.S.",
            summary: "Kenny Barron is a pianist, composer and educator whose graceful, lyrical playing and command of Latin and Caribbean rhythms have made him one of the most respected pianists in jazz. A veteran of Dizzy Gillespie's band and a co-founder of the group Sphere, he is an NEA Jazz Master and a longtime mentor to younger musicians.",
            timeline: [
                LifeEvent(year: "1943", text: "Born Kenneth Barron on June 9 in Philadelphia, part of a musical family and the city's strong jazz tradition."),
                LifeEvent(year: "1961", text: "Joined Dizzy Gillespie's band while still a teenager, gaining experience and international exposure over several years."),
                LifeEvent(year: "1960s", text: "Worked with Freddie Hubbard, Yusef Lateef and Stanley Turrentine, and developed a fluent, lyrical style with Latin influences."),
                LifeEvent(year: "1982", text: "Co-founded Sphere, a quartet devoted to the music of Thelonious Monk, which recorded a series of admired albums."),
                LifeEvent(year: "1991", text: "Recorded the beloved duo album People Time with Stan Getz, one of the most celebrated saxophone-and-piano recordings."),
                LifeEvent(year: "1990s–2000s", text: "Led many trios and quintets, taught at the Juilliard School and Rutgers, and released a steady stream of acclaimed albums."),
                LifeEvent(year: "2010", text: "Named an NEA Jazz Master, recognizing his decades of artistry and education."),
                LifeEvent(year: "present", text: "Continues to record and tour internationally, including the well-received trio album Book of Intuition.")
            ],
            styleText: "Barron combines a warm, lyrical touch with sophisticated harmony and a strong feel for Brazilian, Caribbean and Afro-Cuban rhythms. His lines are fluid and melodic, his comping supportive and colorful, and he moves easily between straight-ahead swing and Latin grooves. He blends the heritage of Monk, Powell and Evans into a personal, accessible voice.",
            works: [
                "You Had Better Listen (1968)",
                "Sambao (1992)",
                "People Time, with Stan Getz (1991)",
                "Wanton Spirit (1994)",
                "Spirit Song (1999)",
                "Book of Intuition (2016)"
            ],
            historyText: "Kenny Barron is one of the most consistently excellent and influential pianists in contemporary jazz, bridging hard bop, the Monk heritage and Latin jazz. His long teaching career and wide-ranging recordings have made him a central figure in the modern mainstream, and his lyrical, rhythmic playing continues to set a high standard."
        )
    }

    // MARK: Keith Jarrett

    private static var keithJarrett: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .keithJarrrett,
            displayName: "Keith Jarrett",
            instrumentGroup: "Piano",
            avatarImageName: "KeithJarrett",
            photoImageName: "KeithJarrettPhoto",
            photoCredit: "Photo: ABC/Impulse! Records publicity, photographer unknown. Public domain via Wikimedia Commons.",
            lifespan: "May 8, 1945 – present",
            birthPlace: "Allentown, Pennsylvania, U.S.",
            summary: "Keith Jarrett is a pianist and composer of extraordinary range, known for his completely improvised solo concerts, his gospel-and-blues invention and his long-running standards trio. The Köln Concert became one of the best-selling solo piano albums in history, and he is regarded as one of the most distinctive improvisers in jazz.",
            timeline: [
                LifeEvent(year: "1945", text: "Born May 8 in Allentown, Pennsylvania, a child prodigy with perfect pitch who played piano professionally before his teens."),
                LifeEvent(year: "1960s", text: "After studying briefly, he moved to New York and joined Art Blakey's Jazz Messengers and then Charles Lloyd's popular quartet."),
                LifeEvent(year: "1970–71", text: "Played electric and acoustic keyboards with Miles Davis during his fusion period, appearing on several albums."),
                LifeEvent(year: "1971", text: "Began his long association with ECM Records, leading both an American quartet and pursuing solo work."),
                LifeEvent(year: "1975", text: "The Köln Concert, a fully improvised solo performance, became a surprise worldwide hit and a landmark of solo piano."),
                LifeEvent(year: "1970s", text: "Released the ambitious Sun Bear Concerts and continued his solo concerts, blending free improvisation with gospel, blues and classical echoes."),
                LifeEvent(year: "1983", text: "Formed the standards trio with Gary Peacock and Jack DeJohnette, which recorded and toured extensively for decades."),
                LifeEvent(year: "2000s", text: "The trio and solo concerts drew devoted audiences, with Jarrett's spontaneous inventions and vocal, physical playing style."),
                LifeEvent(year: "2018", text: "Suffered strokes that largely ended his public performing, leaving a vast and influential recorded legacy.")
            ],
            styleText: "Jarrett moves fluidly between total free improvisation, gospel vamps, blues, folk-like melodies and extended classical forms. His solo concerts are created entirely in the moment, often with audible groans and rhythmic movement, while his standards trio reworks classic songs with deep interaction and a singing, lyrical touch. His harmonic imagination and ability to develop ideas in real time are exceptional.",
            works: [
                "Life Between the Exit Signs (1968)",
                "The Köln Concert (1975)",
                "Sun Bear Concerts (1976)",
                "My Song (1978)",
                "Standards, Vol. 1 (1983)",
                "The Melody at Night, With You (1999)"
            ],
            historyText: "Keith Jarrett expanded the possibilities of solo piano and spontaneous composition, proving that fully improvised music could reach a mass audience through The Köln Concert. His standards trio helped renew interest in classic jazz songs, and his fearless, individual voice has made him one of the most influential pianists of the late 20th century."
        )
    }

    // MARK: Red Garland

    private static var redGarland: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .redGarland,
            displayName: "Red Garland",
            instrumentGroup: "Piano",
            avatarImageName: "RedGarland",
            photoImageName: "RedGarlandPhoto",
            photoCredit: "Photo: Brian McMillen, licensed CC BY-SA 3.0 via Wikimedia Commons.",
            lifespan: "May 13, 1923 – April 23, 1984",
            birthPlace: "Dallas, Texas, U.S.",
            summary: "William \"Red\" Garland was a pianist whose relaxed, swinging style and signature block chords made him the anchor of Miles Davis' first great quintet. With a warm touch and distinctive comping, he helped define the hard bop piano sound and recorded a series of admired albums as a leader.",
            timeline: [
                LifeEvent(year: "1923", text: "Born William McKinley Garland Jr. on May 13 in Dallas, Texas. He was an amateur boxer before turning fully to music."),
                LifeEvent(year: "1940s", text: "Developed his playing in groups around Texas and the East Coast, absorbing the new bebop language."),
                LifeEvent(year: "1955", text: "Joined Miles Davis' quintet, forming a celebrated rhythm section with Paul Chambers and Philly Joe Jones."),
                LifeEvent(year: "1956–58", text: "Recorded the influential Miles albums Relaxin', Steamin', Workin' and Cookin', and his own A Garland of Red."),
                LifeEvent(year: "1950s", text: "Popularized his block-chord technique, where the hands lock into full, ringing chords in a smooth, swinging style."),
                LifeEvent(year: "1958–62", text: "Left Davis and eventually returned to Texas, playing locally and recording less frequently for a period."),
                LifeEvent(year: "1970s", text: "Enjoyed a revival, recording again and performing at festivals as his classic work was rediscovered."),
                LifeEvent(year: "1984", text: "Died on April 23 in Dallas, aged 60, remembered as a master of the block chord and relaxed swing.")
            ],
            styleText: "Garland is best known for his block chords — full, locked-hand voicings played in a smooth, rhythmic way that gave the piano a rich, orchestral sound. His touch was warm and unhurried, with a relaxed sense of swing and tasteful use of space and dynamics. He could also play crisp single-note lines, but his comping and chordal work were his signature.",
            works: [
                "A Garland of Red (1956)",
                "All Mornin' Long (1957)",
                "Red's Good Groove (1957)",
                "All Alone (1960)",
                "Miles Davis, Relaxin' (1958)",
                "The Red Garland Trio (1958)"
            ],
            historyText: "Red Garland's block chords and relaxed, bluesy swing were central to the hard bop piano vocabulary and the celebrated Miles Davis rhythm section. His influence on later pianists' chordal comping and his own swinging trio records keep him an important figure in the transition from bebop to hard bop."
        )
    }

    // MARK: Cedar Walton

    private static var cedarWalton: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .cedarWalton,
            displayName: "Cedar Walton",
            instrumentGroup: "Piano",
            avatarImageName: "CedarWalton",
            photoImageName: "CedarWaltonPhoto",
            photoCredit: "Photo: Sven Petersen, 2001. Public domain via Wikimedia Commons.",
            lifespan: "January 17, 1934 – August 19, 2013",
            birthPlace: "Dallas, Texas, U.S.",
            summary: "Cedar Walton was a hard bop pianist, composer and arranger whose strong, swinging playing and memorable originals made him a respected figure for over half a century. Rooted in the Jazz Messengers, he wrote enduring tunes such as Bolivia and Firm Roots and was named an NEA Jazz Master.",
            timeline: [
                LifeEvent(year: "1934", text: "Born Cedar Anthony Walton Jr. on January 17 in Dallas, Texas, where he began piano and absorbed jazz and blues."),
                LifeEvent(year: "1955–58", text: "Served in the Army, playing in a band that included Wayne Shorter and Billy Higgins, then moved to New York."),
                LifeEvent(year: "1960", text: "Joined Art Blakey's Jazz Messengers, a key period in which he developed his hard bop style and composing."),
                LifeEvent(year: "1960s", text: "Worked with leading hard bop groups and began recording his own material, including the tunes Mosaic and Ugetsu."),
                LifeEvent(year: "1975", text: "Co-founded the group Eastern Rebellion, which made a series of well-regarded albums."),
                LifeEvent(year: "1980s–90s", text: "Led trios and recorded prolifically, with originals such as Bolivia and Firm Roots becoming jazz standards."),
                LifeEvent(year: "2010", text: "Named an NEA Jazz Master in honor of his lifetime of hard bop music."),
                LifeEvent(year: "2013", text: "Died on August 19 in New York City, aged 79, leaving a lasting body of swinging, melodic work.")
            ],
            styleText: "Walton played with a firm, percussive touch and a strong, driving swing, blending blues feeling with sophisticated hard bop harmony. His comping was robust and supportive, and his lines were clear and melodic. As a composer he wrote harmonically inviting, memorable themes that became favorites of other musicians.",
            works: [
                "Cedar! (1967)",
                "Spectrum (1968)",
                "Eastern Rebellion (1975)",
                "Bolivia (1990)",
                "Firm Roots (1993)",
                "As Long as There's Music (1990)"
            ],
            historyText: "Cedar Walton was a pillar of the hard bop mainstream, carrying the Messengers' tradition into a long career as a pianist and composer. His originals have entered the standard repertoire, and his dependable, swinging artistry made him a beloved figure among musicians and a link to the music's golden age."
        )
    }

    // MARK: Joe Pass

    private static var joePass: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .joePass,
            displayName: "Joe Pass",
            instrumentGroup: "Guitar",
            avatarImageName: "JoePass",
            photoImageName: "JoePassPhoto",
            photoCredit: "Photo: Tom Marcello, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "January 13, 1929 – May 23, 1994",
            birthPlace: "New Brunswick, New Jersey, U.S.",
            summary: "Joe Pass was a guitarist whose solo playing redefined what one jazz guitar could do, weaving melody, walking bass and chords together in real time. After overcoming addiction, he became a star through the solo album Virtuoso and a celebrated partnership with Ella Fitzgerald, earning recognition as one of the greatest guitarists in jazz.",
            timeline: [
                LifeEvent(year: "1929", text: "Born Joseph Anthony Jacobi Passalacqua on January 13 in New Brunswick, New Jersey. He took up guitar young and was playing professionally as a teenager."),
                LifeEvent(year: "1940s", text: "Toured with big bands and small groups, but heroin addiction derailed his career and led to years of instability and imprisonment."),
                LifeEvent(year: "1961", text: "Recorded Sounds of Synanon while recovering at the Synanon treatment center, marking his return to music and drawing critical praise."),
                LifeEvent(year: "1960s", text: "Rebuilt his career in Los Angeles as a studio player and accompanist, refining his solo and chord-melody approach."),
                LifeEvent(year: "1973", text: "The solo album Virtuoso on Pablo Records became a sensation, displaying his complete command of unaccompanied guitar."),
                LifeEvent(year: "1973–86", text: "Recorded a series of beloved duo albums with Ella Fitzgerald, including Take Love Easy and Easy Living."),
                LifeEvent(year: "1980s", text: "Won multiple Grammy awards and toured worldwide, teaching through influential clinics and method books."),
                LifeEvent(year: "1994", text: "Died of cancer on May 23 in Los Angeles, aged 65, leaving a legacy as the master of solo jazz guitar.")
            ],
            styleText: "Pass could play melody, bass line and harmony simultaneously on one guitar, using walking bass lines under improvised melodies and rich substitute chords. His chord-melody style and fluent single-note lines were supported by flawless technique and a deep knowledge of harmony. He made complex arrangements sound effortless and swinging, setting the standard for solo jazz guitar.",
            works: [
                "Sounds of Synanon (1962)",
                "Virtuoso (1973)",
                "Virtuoso II (1976)",
                "For Django (1964)",
                "Take Love Easy, with Ella Fitzgerald (1973)",
                "Portraits of Duke Ellington (1974)"
            ],
            historyText: "Joe Pass transformed jazz guitar from primarily an ensemble or single-line instrument into a complete solo voice, and his Virtuoso records remain a benchmark for chord-melody playing. His duo work with Ella Fitzgerald and his teaching materials spread his influence widely, making him a foundational figure for generations of jazz guitarists."
        )
    }

    // MARK: Wes Montgomery

    private static var wesMontgomery: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .wesMontgomery,
            displayName: "Wes Montgomery",
            instrumentGroup: "Guitar",
            avatarImageName: "WesMontgomery",
            photoImageName: "WesMontgomeryPhoto",
            photoCredit: "Photo: first published by Gibson, Inc. Public domain via Wikimedia Commons.",
            lifespan: "March 6, 1923 – June 15, 1968",
            birthPlace: "Indianapolis, Indiana, U.S.",
            summary: "Wes Montgomery was a self-taught guitarist whose warm thumb-plucked tone, octave lines and block chords made him one of the most influential and beloved guitarists in jazz history. From hard bop classics to popular crossover hits, he created a signature sound that reshaped jazz guitar and reached a wide audience.",
            timeline: [
                LifeEvent(year: "1923", text: "Born John Leslie Montgomery on March 6 in Indianapolis, Indiana. He taught himself guitar late, reportedly practicing quietly after long work shifts."),
                LifeEvent(year: "1948", text: "Joined Lionel Hampton's band and toured, developing his technique while using his thumb rather than a pick for a softer tone."),
                LifeEvent(year: "1959", text: "Cannonball Adderley heard him in Indianapolis and helped bring him to national attention and a recording contract."),
                LifeEvent(year: "1960", text: "The Incredible Jazz Guitar of Wes Montgomery introduced his octave and block-chord style and became a landmark guitar album."),
                LifeEvent(year: "1960s", text: "Recorded a string of acclaimed jazz albums including Full House and Smokin' at the Half Note with the Wynton Kelly trio."),
                LifeEvent(year: "1965–68", text: "Made popular, orchestral crossover albums such as Bumpin' and Goin' Out of My Head that brought him commercial success and Grammy awards."),
                LifeEvent(year: "1968", text: "Died suddenly of a heart attack on June 15 in Indianapolis, aged 45, at the peak of his fame.")
            ],
            styleText: "Montgomery plucked with the soft side of his thumb for a warm, mellow tone and built solos in layers: single-note lines, then melodic octaves, then full block chords. He avoided a pick, used little vibrato and developed a rhythmic, swinging approach that became instantly recognizable. His improvisation was melodic and blues-based, balancing technical sophistication with warmth.",
            works: [
                "The Incredible Jazz Guitar of Wes Montgomery (1960)",
                "Full House (1962)",
                "Smokin' at the Half Note (1965)",
                "Bumpin' (1965)",
                "Four on Six (1960)",
                "Goin' Out of My Head (1968)"
            ],
            historyText: "Wes Montgomery's thumb technique, octave lines and block chords became the most imitated vocabulary in jazz guitar, influencing nearly every guitarist who followed, including George Benson and Pat Martino. His crossover success broadened the audience for jazz, and his early hard bop records remain touchstones of the instrument."
        )
    }

    // MARK: Pat Martino

    private static var patMartino: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .patMartino,
            displayName: "Pat Martino",
            instrumentGroup: "Guitar",
            avatarImageName: "PatMartino",
            photoImageName: "PatMartinoPhoto",
            photoCredit: "Photo: Tom Beetz, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "August 25, 1944 – November 1, 2021",
            birthPlace: "Philadelphia, Pennsylvania, U.S.",
            summary: "Pat Martino was a guitarist of blazing technique and deep theoretical insight whose linear, interval-based style made him a standout in soul jazz and hard bop. After a brain aneurysm left him with amnesia, he famously relearned the guitar from his own records and rebuilt an acclaimed career, becoming an influential teacher as well.",
            timeline: [
                LifeEvent(year: "1944", text: "Born Patrick Carmen Azzara on August 25 in Philadelphia, part of a fertile local jazz-guitar tradition."),
                LifeEvent(year: "1960s", text: "Toured with organists Jack McDuff and Willis Jackson and made his debut album El Hombre, showcasing his rapid, fluid lines."),
                LifeEvent(year: "1967", text: "El Hombre and later albums such as Strings! and East! established him as a leading young guitarist with a distinctive harmonic approach."),
                LifeEvent(year: "1970s", text: "Recorded adventurous fusion and solo works and developed his systematic, interval-based approach to the fretboard."),
                LifeEvent(year: "1980", text: "Surgery for a brain aneurysm caused near-total amnesia; he had to relearn guitar and his own identity from his recordings."),
                LifeEvent(year: "1980s–90s", text: "Made a remarkable comeback, returning to performing and teaching and publishing the instructional book Linear Expressions."),
                LifeEvent(year: "2000s", text: "Released well-received albums including Live at Yoshi's and Remember: A Tribute to Wes Montgomery."),
                LifeEvent(year: "2021", text: "Died on November 1 in Philadelphia, aged 77, remembered for his intellect, technique and inspiring resilience.")
            ],
            styleText: "Martino played fast, clean, horn-like lines with precise alternate picking and a system based on intervals and symmetric patterns rather than conventional chord positions. His phrasing was fluid and unpredictable, with long flowing runs and a strong sense of swing. He could also play warm chord-melody, but his linear, single-note improvisation was his hallmark.",
            works: [
                "El Hombre (1967)",
                "Strings! (1967)",
                "East! (1968)",
                "Desperado (1970)",
                "Live at Yoshi's (2001)",
                "Remember: A Tribute to Wes Montgomery (2006)"
            ],
            historyText: "Pat Martino's analytical, interval-based approach expanded the conceptual language of jazz guitar, while his recovery from amnesia became one of the music's most remarkable stories. As a performer and educator he influenced generations of guitarists, and his blend of soul-jazz roots with advanced theory keeps his work widely studied."
        )
    }

    // MARK: Grant Green

    private static var grantGreen: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .grantGreen,
            displayName: "Grant Green",
            instrumentGroup: "Guitar",
            avatarImageName: "GrantGreen",
            photoImageName: "GrantGreenPhoto",
            photoCredit: "Photo: Francis Wolff, Blue Note Records publicity. Public domain via Wikimedia Commons.",
            lifespan: "June 6, 1935 – January 31, 1979",
            birthPlace: "St. Louis, Missouri, U.S.",
            summary: "Grant Green was a guitarist whose clear, horn-like single-note lines and deep blues feeling made him one of the most prolific and distinctive voices on Blue Note Records. Equally at home in hard bop, soul jazz and gospel-inflected themes, he built a large catalog that became hugely influential on later acid jazz and funk.",
            timeline: [
                LifeEvent(year: "1935", text: "Born June 6 in St. Louis, Missouri. He began playing professionally as a young man, backing rhythm-and-blues and jazz acts."),
                LifeEvent(year: "1959", text: "Saxophonist Lou Donaldson heard him and brought him to New York, where he was quickly signed by Blue Note."),
                LifeEvent(year: "1961", text: "Debuted with Grant's First Stand and began a remarkable run of recording, often as both leader and sideman."),
                LifeEvent(year: "1960s", text: "Recorded prolifically for Blue Note, including Grantstand, Idle Moments and the gospel-themed Feelin' the Spirit."),
                LifeEvent(year: "1964", text: "Idle Moments, with its long, moody title track, became one of his best-loved and most critically admired albums."),
                LifeEvent(year: "late 1960s", text: "Moved toward grooving, funk-oriented soul jazz that would later be rediscovered by hip-hop and acid-jazz producers."),
                LifeEvent(year: "1970s", text: "After a period away, returned with funk and fusion records and performed widely, though health problems grew."),
                LifeEvent(year: "1979", text: "Died on January 31 in New York City, aged 43, leaving a vast, influential recorded catalog.")
            ],
            styleText: "Green favored a clean, single-note approach, treating the guitar like a horn and rarely playing chords, with a warm, slightly dry tone and strong blues and gospel phrasing. His lines were melodic and swinging, with a relaxed feel even at fast tempos. In his later work he emphasized repetitive grooves and funky rhythms that made his records sample favorites.",
            works: [
                "Grant's First Stand (1961)",
                "Grantstand (1961)",
                "Idle Moments (1964)",
                "Feelin' the Spirit (1963)",
                "Solid (1964)",
                "The Final Comedown (1971)"
            ],
            historyText: "Grant Green's horn-like linear style and deep blues feel made him a defining Blue Note guitarist, and his huge body of work was rediscovered by later funk, acid jazz and hip-hop artists. His melodic, groove-based playing bridges hard bop and soul jazz, and he remains one of the most influential guitarists for groove-oriented jazz."
        )
    }

    // MARK: Kenny Burrell

    private static var kennyBurrell: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .kennyBurrell,
            displayName: "Kenny Burrell",
            instrumentGroup: "Guitar",
            avatarImageName: "KennyBurrell",
            photoImageName: "KennyBurrellPhoto",
            photoCredit: "Photo: Tom Marcello, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "July 31, 1931 – present",
            birthPlace: "Detroit, Michigan, U.S.",
            summary: "Kenny Burrell is a guitarist, composer and educator whose warm, elegant, blues-rooted playing and long association with Duke Ellington's music made him a pillar of mainstream jazz. A respected Blue Note artist and a founder of university jazz studies, he is an NEA Jazz Master whose tasteful style has influenced generations.",
            timeline: [
                LifeEvent(year: "1931", text: "Born Kenneth Earl Burrell on July 31 in Detroit, a city whose jazz scene nurtured many major musicians."),
                LifeEvent(year: "1951", text: "Made his first recordings with Dizzy Gillespie while still a student, gaining early recognition."),
                LifeEvent(year: "1955", text: "Moved to New York and became a busy sideman and Blue Note leader, working with the major figures of hard bop."),
                LifeEvent(year: "1958", text: "Released the well-regarded Kenny Burrell and began a long series of tasteful, blues-inflected albums."),
                LifeEvent(year: "1963", text: "Midnight Blue, featuring the classic Chitlins con Carne, became his signature album and a soul-jazz favorite."),
                LifeEvent(year: "1970s", text: "Developed a second career as an educator, later directing jazz studies at the University of California, Los Angeles."),
                LifeEvent(year: "2005", text: "Named an NEA Jazz Master and became a leading authority on the music of Duke Ellington."),
                LifeEvent(year: "present", text: "Continues to perform and teach, recognized as a living link to the golden age of jazz guitar.")
            ],
            styleText: "Burrell plays with a warm, mellow tone and a relaxed, swinging feel rooted in the blues and the example of Charlie Christian. His lines are lyrical and understated, with tasteful chordal accompaniment and a strong sense of melody over virtuoso flash. He brings an Ellingtonian sophistication to his harmonies and phrasing.",
            works: [
                "Kenny Burrell (1957)",
                "Midnight Blue (1963)",
                "Chitlins con Carne (1963)",
                "Soul Call (1964)",
                "Have Yourself a Soulful Little Christmas (1966)",
                "Guitar Forms (1965)"
            ],
            historyText: "Kenny Burrell represents the elegant, blues-based mainstream of jazz guitar, with a career spanning performing, composing and pioneering academic leadership. His work on Midnight Blue and his devotion to Ellington have made him a respected elder, and his emphasis on tone and taste has shaped the straight-ahead jazz guitar tradition."
        )
    }

    // MARK: John Coltrane

    private static var johnColtrane: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .johnColtrane,
            displayName: "John Coltrane",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "JohnColtrane",
            photoImageName: "JohnColtranePhoto",
            photoCredit: "Photo: Hugo van Gelderen / Anefo, 1961. CC0 via Wikimedia Commons.",
            lifespan: "September 23, 1926 – July 17, 1967",
            birthPlace: "Hamlet, North Carolina, U.S.",
            summary: "John Coltrane was a tenor and soprano saxophonist, composer and bandleader whose relentless spiritual and technical search carried him from hard bop through modal jazz to the avant-garde. From the breakneck Giant Steps to the devotional A Love Supreme, he produced some of the most influential music in jazz and remains an almost sacred figure in the music.",
            timeline: [
                LifeEvent(year: "1926", text: "Born September 23 in Hamlet, North Carolina, and raised in High Point, where he first learned clarinet and alto saxophone."),
                LifeEvent(year: "1945–46", text: "Served in the Navy near the end of World War II, then settled in Philadelphia and switched focus to the tenor saxophone."),
                LifeEvent(year: "1949–54", text: "Played with Dizzy Gillespie's big band and small groups and developed his bebop vocabulary while struggling with addiction."),
                LifeEvent(year: "1955–57", text: "Joined Miles Davis' first great quintet, contributing to key recordings, and was briefly fired over drug problems before overcoming them."),
                LifeEvent(year: "1957", text: "Recorded Blue Train as a leader and spent a pivotal months-long stint with Thelonious Monk, deepening his harmonic command."),
                LifeEvent(year: "1959", text: "Giant Steps introduced a cycle of rapid, difficult chord changes that became a benchmark for saxophone technique."),
                LifeEvent(year: "1960", text: "My Favorite Things made the soprano saxophone prominent again and became a surprise hit, anchoring his classic quartet."),
                LifeEvent(year: "1964", text: "A Love Supreme, a four-part spiritual suite, became his masterpiece and one of the most acclaimed jazz albums ever made."),
                LifeEvent(year: "1965–67", text: "Pursued increasingly free, intense music such as Ascension and Meditations, influencing the emerging avant-garde."),
                LifeEvent(year: "1967", text: "Died of liver cancer on July 17 in Huntington, New York, aged 40, leaving a vast and enduring spiritual legacy.")
            ],
            styleText: "Coltrane's early \"sheets of sound\" packed rapid notes into dense runs; later he explored modal vamps, hypnotic repetition and ever-freer improvisation in service of spiritual expression. His tone was hard and piercing, his phrasing intense and physical, and he practiced obsessively to expand technique. The classic quartet built towering, meditative performances from simple harmonic material.",
            works: [
                "Blue Train (1957)",
                "Giant Steps (1959)",
                "My Favorite Things (1960)",
                "A Love Supreme (1964)",
                "Ascension (1965)",
                "Meditations (1966)"
            ],
            historyText: "John Coltrane is one of the most consequential figures in jazz, reshaping harmony, the role of the soprano saxophone and the very spiritual ambition of the music. His influence spans hard bop, modal and free jazz and reaches far beyond into rock, R&B and religious music. Few musicians have combined such technical mastery with so profound a sense of purpose."
        )
    }

    // MARK: Wayne Shorter

    private static var wayneShorter: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .wayneShorter,
            displayName: "Wayne Shorter",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "WayneShorter",
            photoImageName: "WayneShorterPhoto",
            photoCredit: "Photo: Chris Hakkens, 2012. Licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "August 23, 1933 – March 2, 2023",
            birthPlace: "Newark, New Jersey, U.S.",
            summary: "Wayne Shorter was a tenor and soprano saxophonist and composer widely regarded as jazz's greatest living composer for much of his life. A driving force in Art Blakey's Messengers and Miles Davis' second quintet, he co-founded the fusion group Weather Report and created a body of intricate, atmospheric music that defied easy categories.",
            timeline: [
                LifeEvent(year: "1933", text: "Born August 23 in Newark, New Jersey. He studied music at New York University and developed alongside fellow Newark musicians."),
                LifeEvent(year: "1959", text: "Joined Art Blakey's Jazz Messengers, becoming its principal composer and musical director and writing many enduring pieces."),
                LifeEvent(year: "1964", text: "Joined Miles Davis' second great quintet and released Speak No Evil, a landmark album of his mysterious, melodic compositions."),
                LifeEvent(year: "1964–70", text: "His tunes such as Footprints and Masqualero became the creative core of the Davis quintet's adventurous repertoire."),
                LifeEvent(year: "1970", text: "Co-founded Weather Report with Joe Zawinul, a pioneering fusion band that reached a large audience."),
                LifeEvent(year: "1977", text: "Weather Report's Heavy Weather, featuring Shorter's and the band's hit Birdland, became a defining fusion record."),
                LifeEvent(year: "1980s–90s", text: "Returned to acoustic jazz and collaborated across genres, including work with Joni Mitchell and Steely Dan."),
                LifeEvent(year: "2000s", text: "Formed an acclaimed quartet with younger musicians and won many Grammy awards in a late-career resurgence."),
                LifeEvent(year: "2023", text: "Died on March 2 in Los Angeles, aged 89, leaving one of the richest compositional legacies in jazz.")
            ],
            styleText: "Shorter played with a compact, breathy, vocal-like tone and a spare, suggestive style built on short motifs and well-chosen silences rather than long runs. As a composer he used unusual forms, modal harmonies and evocative melodies that left room for improvisation. His music often feels cinematic and mysterious, blending logic with a kind of controlled spontaneity.",
            works: [
                "Speak No Evil (1964)",
                "Juju (1964)",
                "Footprints (1966)",
                "Native Dancer (1975)",
                "Heavy Weather / Birdland (1977)",
                "Without a Net (2013)"
            ],
            historyText: "Wayne Shorter's compositions are central to the modern jazz repertoire, and his career traced the arc from hard bop through the Miles quintet's innovations to fusion and beyond. His emphasis on composition and collective improvisation changed how jazz groups think about form, and he remained a revered, influential elder until his death."
        )
    }

    // MARK: Sonny Rollins

    private static var sonnyRollins: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .sonnyRollins,
            displayName: "Sonny Rollins",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "SonnyRollins",
            photoImageName: "SonnyRollinsPhoto",
            photoCredit: "Photo: Milestone Records publicity, 1970s. Public domain via Wikimedia Commons.",
            lifespan: "September 7, 1930 – present",
            birthPlace: "New York City, New York, U.S.",
            summary: "Sonny Rollins is a tenor saxophonist and composer whose massive sound, thematic improvisation and marathon solos made him one of the greatest and most individual tenors in jazz. From the landmark Saxophone Colossus to his famous sabbatical practicing on a New York bridge, he built a legendary career on relentless, searching invention.",
            timeline: [
                LifeEvent(year: "1930", text: "Born Walter Theodore Rollins on September 7 in Harlem, New York. He grew up near the center of the bebop revolution."),
                LifeEvent(year: "early 1950s", text: "Recorded with Thelonious Monk, Miles Davis and Clifford Brown and established his bold, hard-swinging tenor voice."),
                LifeEvent(year: "1956", text: "Saxophone Colossus, including the calypso St. Thomas, was widely hailed as one of the greatest jazz albums ever made."),
                LifeEvent(year: "1956", text: "Tenor Madness featured a rare recorded encounter with John Coltrane on the title track."),
                LifeEvent(year: "1959–61", text: "At the height of his fame he retired from public performing to practice intensely, often on the Williamsburg Bridge, to rethink his music."),
                LifeEvent(year: "1962", text: "Returned with The Bridge, a celebrated album with guitarist Jim Hall that confirmed his renewed, more open style."),
                LifeEvent(year: "1960s–70s", text: "Explored avant-garde and groove-based music and recorded the Freedom Suite, a statement on racial struggle."),
                LifeEvent(year: "2000s", text: "Continued touring into his eighties, giving his final public performance in 2014 after more than seven decades of music.")
            ],
            styleText: "Rollins has a huge, commanding tenor tone and builds solos by developing short motifs and quoting melodies, often stretching a single piece into long, spontaneous journeys. He loves calypso and Caribbean rhythms and uses space, repetition and humor. His improvisation is architectural — he develops ideas rather than merely running chord changes, often with relentless rhythmic drive.",
            works: [
                "Saxophone Colossus (1956)",
                "St. Thomas (1956)",
                "Tenor Madness (1956)",
                "The Bridge (1962)",
                "Freedom Suite (1958)",
                "Oleo (1954)"
            ],
            historyText: "Sonny Rollins redefined tenor improvisation through thematic development and the courage to follow his own path, including his famous bridge sabbatical. His recordings and long, searching solos set a standard for individual expression, and he stands as a towering, independent figure alongside Coltrane in the pantheon of tenor saxophonists."
        )
    }

    // MARK: Stan Getz

    private static var stanGetz: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .stanGetz,
            displayName: "Stan Getz",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "StanGetz",
            photoImageName: "StanGetzPhoto",
            photoCredit: "Photo: SAS Scandinavian Airlines publicity. Public domain via Wikimedia Commons.",
            lifespan: "February 2, 1927 – June 6, 1991",
            birthPlace: "Philadelphia, Pennsylvania, U.S.",
            summary: "Stan Getz was a tenor saxophonist whose glowing, breathy tone and lyrical phrasing made him a star of cool jazz and the musician who brought Brazilian bossa nova to the world. The album Getz/Gilberto and the hit The Girl from Ipanema became global sensations and helped define the sound of the 1960s.",
            timeline: [
                LifeEvent(year: "1927", text: "Born February 2 in Philadelphia and raised in New York. He was a teenage prodigy playing professionally while still in school."),
                LifeEvent(year: "1947", text: "Rose to fame with the Woody Herman band, his light, Lester Young-inspired tone earning him the nickname \"The Sound.\""),
                LifeEvent(year: "1950s", text: "Led cool-jazz sessions on the West Coast and recorded the admired Focus, an album with orchestral strings."),
                LifeEvent(year: "1962", text: "Jazz Samba with Charlie Byrd introduced Brazilian bossa nova to American listeners and became a surprise hit."),
                LifeEvent(year: "1964", text: "Getz/Gilberto, with João and Astrud Gilberto and Antonio Carlos Jobim, produced The Girl from Ipanema and won multiple Grammys."),
                LifeEvent(year: "1960s–80s", text: "Continued recording lyrical jazz and fusion, including the duo album People Time with Kenny Barron late in life."),
                LifeEvent(year: "1991", text: "Died of cancer on June 6 in Malibu, California, aged 64, remembered as the master of the warm tenor tone.")
            ],
            styleText: "Getz had one of the most beautiful tones in jazz — warm, breathy and full, influenced by Lester Young's lightness. He played flowing, lyrical lines with relaxed time and a gift for melody, avoiding harshness even at fast tempos. In bossa nova his soft sound blended naturally with the gentle guitar and Portuguese vocals, creating a cool, intimate atmosphere.",
            works: [
                "Focus (1961)",
                "Jazz Samba (1962)",
                "Getz/Gilberto (1964)",
                "The Girl from Ipanema (1964)",
                "Desafinado (1962)",
                "People Time (1991)"
            ],
            historyText: "Stan Getz was the leading voice of the cool-toned tenor and the catalyst for the bossa nova craze that made Brazilian jazz a permanent part of the music. His tone and lyricism influenced generations of saxophonists, and Getz/Gilberto remains one of the best-selling and most beloved jazz albums of all time."
        )
    }

    // MARK: Joe Henderson

    private static var joeHenderson: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .joeHenderson,
            displayName: "Joe Henderson",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "JoeHenderson",
            photoImageName: "JoeHendersonPhoto",
            photoCredit: "Photo: Pino Alpino, 2008. CC0 via Wikimedia Commons.",
            lifespan: "April 24, 1937 – June 30, 2001",
            birthPlace: "Lima, Ohio, U.S.",
            summary: "Joe Henderson was a tenor saxophonist and composer whose powerful, distinctive sound and inventive phrasing made him a major hard bop voice and, decades later, a late-blooming star. After years of esteemed sideman and cult-leader work, a series of 1990s tribute albums brought him wide fame and Grammy recognition.",
            timeline: [
                LifeEvent(year: "1937", text: "Born April 24 in Lima, Ohio. He studied music in college and developed a strong, individual tenor approach."),
                LifeEvent(year: "1962", text: "Moved to New York and quickly found work, co-founding the cooperative group that recorded his debut."),
                LifeEvent(year: "1963", text: "Page One introduced the jazz standard Blue Bossa and his muscular, hard-bop style on Blue Note."),
                LifeEvent(year: "1964–66", text: "Made a run of admired albums including Inner Urge and Mode for Joe and played on Horace Silver's Song for My Father."),
                LifeEvent(year: "1970s", text: "Recorded for several labels and explored fusion and funk while maintaining his acoustic roots."),
                LifeEvent(year: "1980s", text: "Remained a respected but under-recognized figure, working steadily as a sideman and clinician."),
                LifeEvent(year: "1992–96", text: "A series of concept albums on Verve — tributes to Billy Strayhorn, Miles Davis and Jobim — made him a Grammy-winning star."),
                LifeEvent(year: "2001", text: "Died on June 30 in San Francisco, aged 64, after a long career finally crowned by acclaim.")
            ],
            styleText: "Henderson had a big, slightly dry, hard-edged tone and a restless style full of double-time runs, unexpected quotes and rhythmic surprise. He used growls and expressive effects and reworked standard melodies creatively. His playing blended the strength of hard bop with the freedom and harmonic curiosity of the 1960s, always swinging hard.",
            works: [
                "Page One (1963)",
                "Blue Bossa (1963)",
                "Inner Urge (1964)",
                "Mode for Joe (1966)",
                "Lush Life (1992)",
                "So Near, So Far (1993)"
            ],
            historyText: "Joe Henderson was a musician's musician whose powerful, original tenor style graced decades of hard bop before a remarkable late-career renaissance made him a star. His compositions and recordings, especially Page One and Inner Urge, remain influential, and his story shows how deep artistry can eventually receive its full recognition."
        )
    }

    // MARK: Dexter Gordon

    private static var dexterGordon: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .dexterGordon,
            displayName: "Dexter Gordon",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "DexterGordon",
            photoImageName: "DexterGordonPhoto",
            photoCredit: "Photo: Jean-Luc, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "February 27, 1923 – April 25, 1990",
            birthPlace: "Los Angeles, California, U.S.",
            summary: "Dexter Gordon was a tall, big-toned tenor saxophonist and one of the first bebop tenors, whose warm sound and witty, quote-filled playing influenced John Coltrane and Sonny Rollins. After long years as an expatriate in Europe, he made a triumphant homecoming and earned an Oscar nomination for his acting in the film Round Midnight.",
            timeline: [
                LifeEvent(year: "1923", text: "Born February 27 in Los Angeles, the son of a doctor whose patients included jazz musicians. He took up clarinet and then tenor."),
                LifeEvent(year: "1940s", text: "Played with Lionel Hampton and Louis Armstrong and emerged as one of the first tenors to master bebop."),
                LifeEvent(year: "1945–47", text: "His saxophone duels with fellow tenor Wardell Gray, The Chase, became popular recordings and live events."),
                LifeEvent(year: "1950s", text: "Struggled with addiction and imprisonment on drug charges, interrupting his career for much of the decade."),
                LifeEvent(year: "1962", text: "Moved to Europe, settling in Copenhagen and Paris, where he recorded acclaimed albums and found respect and stability."),
                LifeEvent(year: "1962", text: "Go! and A Swingin' Affair, recorded with a strong New York rhythm section, became his most admired albums."),
                LifeEvent(year: "1976", text: "Returned to the United States for the Homecoming concerts and recordings, greeted as a returning hero."),
                LifeEvent(year: "1986", text: "Starred in the film Round Midnight, drawing on his own expatriate life and earning an Academy Award nomination."),
                LifeEvent(year: "1990", text: "Died on April 25 in Philadelphia, aged 67, leaving a legacy as the founding bebop tenor."
                )
            ],
            styleText: "Gordon had a large, warm, behind-the-beat tenor tone and a relaxed, spacious style, inserting witty quotations from other songs and pop melodies into his solos. He played behind the beat with a languid swing and used his commanding height and sound for dramatic, conversational phrasing. His ballads were tender, his up-tempo work confident and swinging.",
            works: [
                "Go! (1962)",
                "A Swingin' Affair (1962)",
                "Our Man in Paris (1963)",
                "Homecoming (1976)",
                "The Chase (1947)",
                "Round Midnight (1986 film)"
            ],
            historyText: "Dexter Gordon was the first great bebop tenor, translating Parker's language to the larger horn and directly inspiring Coltrane and Rollins. His long European exile and triumphant return, crowned by Round Midnight, made him a symbol of the jazz expatriate experience. His big tone and genial, quote-rich style keep him a beloved foundational figure."
        )
    }

    // MARK: Warne Marsh

    private static var warneMarsh: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .warneMarsh,
            displayName: "Warne Marsh",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "WarneMarsh",
            photoImageName: "WarneMarshPhoto",
            photoCredit: "Photo: Rob Bogaerts / Anefo, 1982. CC0 via Wikimedia Commons.",
            lifespan: "October 26, 1927 – December 18, 1987",
            birthPlace: "Los Angeles, California, U.S.",
            summary: "Warne Marsh was a tenor saxophonist and the most devoted instrumental disciple of pianist Lennie Tristano, playing long, even, unaccented lines of remarkable subtlety. A cult figure of cool jazz and free improvisation, he was admired by fellow musicians for his pure intonation and refusal to rely on cliché.",
            timeline: [
                LifeEvent(year: "1927", text: "Born October 26 in Los Angeles. He came into the orbit of the blind pianist and teacher Lennie Tristano as a young man."),
                LifeEvent(year: "late 1940s", text: "Studied with Tristano in New York alongside Lee Konitz, absorbing the school's long-line, cool aesthetic."),
                LifeEvent(year: "1950s", text: "Recorded the early free-jazz pieces with the Tristano group and made his debut albums as a leader."),
                LifeEvent(year: "1956", text: "Released Marshmallow and other recordings showcasing his even, flowing tenor phrasing."),
                LifeEvent(year: "1960s–70s", text: "Worked largely outside the commercial spotlight, in small groups and reunions with Konitz and other Tristano alumni."),
                LifeEvent(year: "1975", text: "The Copenhagen concert recordings and later albums drew renewed respect for his uncompromising art."),
                LifeEvent(year: "1987", text: "Died of a heart attack on December 18 while performing on stage in Los Angeles, aged 60, doing what he loved.")
            ],
            styleText: "Marsh played exceptionally long, even, legato lines with little vibrato and few obvious accents, letting the rhythm section carry the swing while his horn flowed almost without breath. He avoided blues clichés and dramatic effects in favor of pure melodic invention and precise intonation. His improvisation felt calm and cerebral yet deeply swinging in the Tristano manner.",
            works: [
                "Marshmallow (1956)",
                "The Art of Improvising (1959)",
                "All Music (1976)",
                "The Unissued 1975 Copenhagen Concert",
                "Star Highs (1982)",
                "A Ballad Album (1983)"
            ],
            historyText: "Warne Marsh was the purest exponent of the Tristano school's long-line, anti-cliché aesthetic, which anticipated free jazz and cool jazz. Though never a popular star, he was deeply respected by peers and later improvisers for his integrity and subtle control. He remains a musician's musician and a key link in a distinctive alternative strand of modern jazz."
        )
    }

    // MARK: Oliver Nelson

    private static var oliverNelson: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .oliverNelson,
            displayName: "Oliver Nelson",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "OliverNelson",
            photoImageName: nil,
            photoCredit: "No public-domain or open-licensed photograph is available; the app's illustrated avatar is shown.",
            lifespan: "June 4, 1932 – October 28, 1975",
            birthPlace: "St. Louis, Missouri, U.S.",
            summary: "Oliver Nelson was a saxophonist, composer and arranger best remembered for the album The Blues and the Abstract Truth and its haunting centerpiece Stolen Moments. He became one of the busiest arrangers in jazz and a successful composer for film and television, celebrated for his polished, sophisticated writing for large ensembles.",
            timeline: [
                LifeEvent(year: "1932", text: "Born June 4 in St. Louis, Missouri, into a musical family. He learned saxophone and played in local territory bands."),
                LifeEvent(year: "1950s", text: "Served in the Marines and studied music at university, then led groups and recorded hard bop albums as a saxophonist."),
                LifeEvent(year: "1961", text: "The Blues and the Abstract Truth, with an all-star band, produced the classic Stolen Moments and established his arranging reputation."),
                LifeEvent(year: "1960s", text: "Became a highly sought-after arranger and leader, recording large-ensemble albums such as Afro/American Sketches."),
                LifeEvent(year: "1967", text: "Moved to Los Angeles and found major success composing and arranging for television and film."),
                LifeEvent(year: "1970s", text: "Scored popular shows including The Six Million Dollar Man and worked with pop, jazz and symphonic artists."),
                LifeEvent(year: "1975", text: "Died suddenly of a heart attack on October 28 in Los Angeles, aged 43, at the height of his arranging career.")
            ],
            styleText: "Nelson's arranging blended blues, bebop and modern classical writing with clear orchestration and rich, colorful voicings for horns and strings. His own saxophone playing was hard-bop and capable, but his lasting achievement is his composition and arranging. Stolen Moments shows his gift for moody, memorable melodies and sophisticated ensemble writing.",
            works: [
                "The Blues and the Abstract Truth (1961)",
                "Stolen Moments (1961)",
                "Afro/American Sketches (1961)",
                "Hoe Down (1961)",
                "More Blues and the Abstract Truth (1964)",
                "The Six Million Dollar Man (1970s score)"
            ],
            historyText: "Oliver Nelson's The Blues and the Abstract Truth and Stolen Moments secured his place among jazz's great arranger-composers, and his Hollywood work made him a bridge between jazz and screen music. His clear, blues-inflected orchestration influenced later big-band and studio writing, and his early death cut short a major career."
        )
    }

    // MARK: George Coleman

    private static var georgeColeman: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .georgeColeman,
            displayName: "George Coleman",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "GeorgeColeman",
            photoImageName: "GeorgeColemanPhoto",
            photoCredit: "Photo: Sunspot Soldier, licensed CC BY-SA 3.0 via Wikimedia Commons.",
            lifespan: "March 8, 1935 – present",
            birthPlace: "Memphis, Tennessee, U.S.",
            summary: "George Coleman is a big-toned tenor saxophonist whose hard-driving, blues-rooted playing made him a key member of Miles Davis' 1960s band and a featured voice on Herbie Hancock's Maiden Voyage. Long admired by fellow musicians, he was named an NEA Jazz Master after decades of robust, straight-ahead work.",
            timeline: [
                LifeEvent(year: "1935", text: "Born March 8 in Memphis, Tennessee, a city that produced many soulful jazz and blues players."),
                LifeEvent(year: "1950s", text: "Toured with B.B. King and other groups before moving to Chicago and joining Max Roach's band."),
                LifeEvent(year: "1963–64", text: "Joined Miles Davis, recording Seven Steps to Heaven and the live My Funny Valentine and Four & More albums."),
                LifeEvent(year: "1965", text: "Played the tenor solo on Herbie Hancock's Maiden Voyage, one of the most admired modal jazz records."),
                LifeEvent(year: "1960s–70s", text: "Worked with Lee Morgan, Chet Baker and his own quartets, developing a strong, soulful personal style."),
                LifeEvent(year: "1978", text: "Amsterdam After Dark became one of his best-known albums as a leader."),
                LifeEvent(year: "2015", text: "Named an NEA Jazz Master, recognizing his powerful, enduring contribution to the tenor tradition."),
                LifeEvent(year: "present", text: "Continues to perform and record, his big Memphis tone and hard swing largely unchanged.")
            ],
            styleText: "Coleman has a large, full, commanding tenor tone and a driving, hard-swinging style steeped in Memphis blues and gospel. His lines are bold and assertive, with strong articulation and a sure sense of swing, and he builds solos with confident momentum. He represents the muscular, blues-based branch of hard bop tenor playing.",
            works: [
                "Seven Steps to Heaven (1963)",
                "My Funny Valentine (1964)",
                "Maiden Voyage (1965)",
                "Amsterdam After Dark (1978)",
                "At Yoshi's (1989)",
                "Danger High Voltage (1970)"
            ],
            historyText: "George Coleman's powerful tenor was central to an important Miles Davis band and the classic Maiden Voyage, and his uncompromising blues-driven style has kept him a respected figure for over sixty years. His belated NEA recognition confirmed what musicians had long known about his commanding artistry."
        )
    }

    // MARK: Jimmy Heath

    private static var jimmyHeath: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .jimmyHeath,
            displayName: "Jimmy Heath",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "JimmyHeath",
            photoImageName: "JimmyHeathPhoto",
            photoCredit: "Photo: John Mathew Smith / celebrity-photos, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "October 25, 1926 – January 19, 2020",
            birthPlace: "Philadelphia, Pennsylvania, U.S.",
            summary: "Jimmy Heath was a tenor saxophonist, composer and arranger whose warm, Parker-inspired playing and prolific writing made him a respected elder of hard bop. With his brothers Percy and Albert he led the Heath Brothers, and he was an influential educator and an NEA Jazz Master whose career spanned seven decades.",
            timeline: [
                LifeEvent(year: "1926", text: "Born James Edward Heath on October 25 in Philadelphia, the eldest of the musical Heath brothers."),
                LifeEvent(year: "1940s", text: "Played with Dizzy Gillespie and other bebop leaders and led his own group, earning the nickname \"Little Bird\" for his Parker-like alto."),
                LifeEvent(year: "1950s", text: "A drug conviction led to a long prison term; on release he rebuilt his career, switched mainly to tenor and focused on composing."),
                LifeEvent(year: "1960s", text: "Recorded a series of albums as a leader and wrote many compositions and arrangements for other musicians."),
                LifeEvent(year: "1975", text: "Formed the Heath Brothers with bassist Percy and drummer Albert, a popular group that recorded and toured for years."),
                LifeEvent(year: "1980s–2000s", text: "Taught at Queens College and other schools, mentoring generations while continuing to perform and record."),
                LifeEvent(year: "2003", text: "Named an NEA Jazz Master for his lifetime of playing, composing and teaching."),
                LifeEvent(year: "2020", text: "Died on January 19 in Loganville, Georgia, aged 93, leaving a rich legacy of music and students.")
            ],
            styleText: "Heath played with a warm, rounded tenor tone and a lyrical, Parker-influenced bebop vocabulary, later adding his own polished compositional voice. His arranging for small groups and big bands was clear and swinging, and his melodies were thoughtful and well crafted. He valued elegance and substance over raw power.",
            works: [
                "The Thumper (1959)",
                "The Quota (1961)",
                "Gemini (1975)",
                "For Minors Only (1975)",
                "Little Man Big Band (1992)",
                "Togetherness (2011)"
            ],
            historyText: "Jimmy Heath was a cornerstone of Philadelphia jazz and a model of artistic longevity, moving from bebop sideman to composer, Heath Brothers leader and beloved educator. His many compositions and students extended his influence far beyond his own recordings, and his warm, dignified artistry made him a treasured elder statesman."
        )
    }

    // MARK: Wardell Gray

    private static var wardellGray: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .wardellGray,
            displayName: "Wardell Gray",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "WardellGray",
            photoImageName: nil,
            photoCredit: "No public-domain or open-licensed photograph is available; the app's illustrated avatar is shown.",
            lifespan: "February 13, 1921 – May 25, 1955",
            birthPlace: "Oklahoma City, Oklahoma, U.S.",
            summary: "Wardell Gray was a smooth, fluent tenor saxophonist who carried the light Lester Young sound into bebop and became famous for his tenor battles with Dexter Gordon. A favorite of the Count Basie circle and a gifted improviser, his promising career ended under mysterious circumstances in the Nevada desert at age 34.",
            timeline: [
                LifeEvent(year: "1921", text: "Born February 13 in Oklahoma City and raised in Detroit, where he took up the tenor and developed a Lester Young-inspired sound."),
                LifeEvent(year: "1943–46", text: "Joined Earl Hines' band and then worked on the West Coast, becoming a fixture of the Los Angeles bebop scene."),
                LifeEvent(year: "1947", text: "His recorded tenor duel with Dexter Gordon, The Chase, became a hit and a celebrated showcase of bebop tenor playing."),
                LifeEvent(year: "1948–50", text: "Worked with Count Basie and Benny Goodman and recorded the witty vocal-based piece Twisted and other small-group sides."),
                LifeEvent(year: "early 1950s", text: "Continued to draw praise for his fluid, even-toned improvising despite growing drug problems."),
                LifeEvent(year: "1955", text: "Found dead on May 25 in the desert outside Las Vegas after a club engagement; the exact circumstances remain unclear, and he was 34.")
            ],
            styleText: "Gray had a light, smooth, even tenor tone in the Lester Young tradition but added bebop's faster harmonic movement and long, flowing lines. His phrasing was relaxed and polished, and he could match Dexter Gordon's energy in their duels while keeping his own cool sound. His improvisation was melodic and technically assured.",
            works: [
                "The Chase, with Dexter Gordon (1947)",
                "Twisted (1949)",
                "The Squirrel (1949)",
                "Just You, Just Me (1949)",
                "Easy Living (1949)",
                "Southside, with Basie (1950)"
            ],
            historyText: "Wardell Gray was a bridge between the cool Lester Young tenor style and West Coast bebop, his duels with Dexter Gordon becoming part of jazz folklore. His early death robbed jazz of a major talent, and his smooth, fluent recordings keep him an admired, somewhat tragic figure of the bebop era."
        )
    }

    // MARK: Bob Berg

    private static var bobBerg: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .bobBerg,
            displayName: "Bob Berg",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "BobBerg",
            photoImageName: "BobBergPhoto",
            photoCredit: "Photo: Brian McMillen, licensed CC BY-SA 3.0 via Wikimedia Commons.",
            lifespan: "April 7, 1951 – December 5, 2002",
            birthPlace: "New York City, New York, U.S.",
            summary: "Bob Berg was a powerful tenor saxophonist who moved from hard bop with Horace Silver and Cedar Walton to electrified fusion as a member of Miles Davis' 1980s band and a leader of his own groove groups. His Coltrane-inspired intensity and strong tone made him a prominent voice of modern jazz before a fatal traffic accident.",
            timeline: [
                LifeEvent(year: "1951", text: "Born Robert Berg on April 7 in Brooklyn, New York. He studied at the High School of Performing Arts and developed a strong technique."),
                LifeEvent(year: "1973–76", text: "Joined Horace Silver's band, building his hard bop credentials and rhythmic drive."),
                LifeEvent(year: "1977–81", text: "Worked with Cedar Walton's groups, deepening his acoustic, straight-ahead playing."),
                LifeEvent(year: "1984–87", text: "Joined Miles Davis' electric band, touring internationally and recording albums such as You're Under Arrest."),
                LifeEvent(year: "1987–90s", text: "Led his own fusion and crossover bands, recording albums such as Cycles and Back Roads and reaching a wide audience."),
                LifeEvent(year: "1990s", text: "Returned increasingly to acoustic jazz, collaborating with Mike Stern and other modern players."),
                LifeEvent(year: "2002", text: "Died on December 5 in a car accident near East Hampton, New York, aged 51, at a productive point in his career.")
            ],
            styleText: "Berg played with a big, hard, Coltrane-influenced tone and intense, rhythmic energy, comfortable in both acoustic hard bop and electric fusion. His lines were fast and aggressive with strong blues feeling, and he used modern harmonies and grooves. He could also play tender ballads, but his strength was high-energy, driving improvisation.",
            works: [
                "New Birth (1978)",
                "Cycles (1988)",
                "In the Shadows (1990)",
                "Back Roads (1991)",
                "Short Stories (1995)",
                "Miles Davis, You're Under Arrest (1985)"
            ],
            historyText: "Bob Berg embodied the modern saxophonist able to move between hard bop and electric fusion, his work with Miles Davis placing him in the mainstream of 1980s jazz. His powerful playing and groove-oriented albums influenced a generation, and his sudden death cut short a still-developing career."
        )
    }

    // MARK: Dave Liebman

    private static var daveLiebman: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .daveLiebman,
            displayName: "Dave Liebman",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "DaveLiebman",
            photoImageName: "DaveLiebmanPhoto",
            photoCredit: "Photo: OhWeh, licensed CC BY-SA 2.5 via Wikimedia Commons.",
            lifespan: "September 4, 1946 – present",
            birthPlace: "New York City, New York, U.S.",
            summary: "Dave Liebman is a saxophonist, flutist, composer and educator, especially renowned as a soprano saxophone master and a scholar of John Coltrane. After stints with Elvin Jones and Miles Davis, he led his own groups and became one of the most influential teachers and theorists in modern jazz, named an NEA Jazz Master.",
            timeline: [
                LifeEvent(year: "1946", text: "Born David Liebman on September 4 in Brooklyn, New York. He studied history and music and was deeply affected by Coltrane."),
                LifeEvent(year: "1970–74", text: "Joined Elvin Jones' group, a direct link to the Coltrane quartet, and developed his free and modal approach."),
                LifeEvent(year: "1973–74", text: "Toured and recorded with Miles Davis' electric band during its fusion period."),
                LifeEvent(year: "1974", text: "Founded the cooperative Lookout Farm, an early fusion group that recorded an admired album."),
                LifeEvent(year: "1970s–80s", text: "Led many groups and increasingly concentrated on the soprano saxophone and on teaching."),
                LifeEvent(year: "1990s", text: "Founded the International Association of Schools of Jazz and wrote influential books on improvisation and Coltrane."),
                LifeEvent(year: "2011", text: "Named an NEA Jazz Master for his performing, composing and educational work."),
                LifeEvent(year: "present", text: "Continues to record, teach and tour worldwide, a leading authority on the soprano and on modern improvisation.")
            ],
            styleText: "Liebman's soprano playing is piercing and expressive, using modal vamps, free forms and wide-interval lines with a distinctive, vocal-like intensity. On tenor he draws on Coltrane and the avant-garde, and his improvisation often explores open, atmospheric structures. He pairs intellectual rigor with deep emotion and a strong sense of musical history.",
            works: [
                "Lookout Farm (1974)",
                "Drum Ode (1974)",
                "Pendulum (1978)",
                "The Loneliness of a Long Distance Runner (1979)",
                "What It Is (1980)",
                "Tribute to John Coltrane (1987)"
            ],
            historyText: "Dave Liebman is one of the foremost soprano saxophonists and jazz educators of the modern era, carrying the Coltrane legacy through his work with Elvin Jones and into his own theoretical writing. His teaching institutions and books have shaped how improvisation is taught worldwide, making him a major intellectual force in the music."
        )
    }

    // MARK: Lester Young

    private static var lesterYoung: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .lesterYoung,
            displayName: "Lester Young",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "LesterYoung",
            photoImageName: "LesterYoungPhoto",
            photoCredit: "Photo: Gjon Mili, Time Inc., 1944. Public domain via Wikimedia Commons.",
            lifespan: "August 27, 1909 – March 15, 1959",
            birthPlace: "Woodville, Mississippi, U.S.",
            summary: "Lester Young was a tenor saxophonist whose light, airy tone and relaxed, sideways phrasing revolutionized jazz and helped create cool jazz. The star soloist of the Count Basie band and a close partner of Billie Holiday, he offered a radical alternative to the heavy Coleman Hawkins style and influenced nearly every later saxophonist.",
            timeline: [
                LifeEvent(year: "1909", text: "Born August 27 in Woodville, Mississippi, and raised in a musical family that toured the Midwest as a band."),
                LifeEvent(year: "1920s–30s", text: "Played with territory bands and briefly with Fletcher Henderson, developing a lighter approach that clashed with the Hawkins style."),
                LifeEvent(year: "1933", text: "First worked with Count Basie in Kansas City, beginning the partnership that made his name."),
                LifeEvent(year: "1936–40", text: "With the Basie band he made landmark recordings such as Lester Leaps In and his solos on One O'Clock Jump."),
                LifeEvent(year: "1937–40", text: "His close musical friendship with Billie Holiday produced classic recordings; they nicknamed each other \"Pres\" and \"Lady Day.\""),
                LifeEvent(year: "1944", text: "Drafted into the Army, he suffered harsh treatment and a court-martial, a trauma that deeply affected him."),
                LifeEvent(year: "1946–50s", text: "Resumed recording with Norman Granz, including the admired sessions with the Oscar Peterson trio."),
                LifeEvent(year: "1959", text: "Died on March 15 in New York City, aged 49, while on an engagement, leaving a revolutionary legacy.")
            ],
            styleText: "Young played with a light, dry, breathy tone and held the saxophone at an unusual angle, phrasing behind the beat in long, flowing, melodic lines with subtle vibrato. Where Hawkins was hot and heavy, Young was cool and relaxed, leaving space and treating improvisation like spontaneous melody. He invented much of the vocabulary and even the slang of the cool-jazz attitude.",
            works: [
                "Lester Leaps In (1939)",
                "One O'Clock Jump, with Basie (1937)",
                "These Foolish Things (1946)",
                "Lester Young with the Oscar Peterson Trio (1952)",
                "Lester's Blues (1947)",
                "Lady Day & Pres recordings (1937–41)"
            ],
            historyText: "Lester Young was one of the most influential saxophonists in jazz history, his light tone and behind-the-beat phrasing founding the cool-jazz tradition and inspiring Stan Getz, Lee Konitz and countless others. His work with Basie and Holiday defined an era, and his personal language and style made him a symbol of artistic individuality."
        )
    }

    // MARK: Joe Lovano

    private static var joeLovano: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .joeLovano,
            displayName: "Joe Lovano",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "JoeLovano",
            photoImageName: "JoeLovanoPhoto",
            photoCredit: "Photo: Alex Lozupone, licensed CC BY 4.0 via Wikimedia Commons.",
            lifespan: "December 29, 1952 – present",
            birthPlace: "Cleveland, Ohio, U.S.",
            summary: "Joe Lovano is a tenor saxophonist, multi-instrumentalist and composer whose warm, expansive, freewheeling music draws on the whole history of jazz. A late-blooming bandleader who became a Blue Note star, he moves between hard bop, free jazz and big bands and is an NEA Jazz Master known for his rich tone and restless creativity.",
            timeline: [
                LifeEvent(year: "1952", text: "Born Joseph Salvatore Lovano on December 29 in Cleveland, the son of a working saxophonist who taught him the fundamentals."),
                LifeEvent(year: "1971–75", text: "Studied at Berklee and then joined the organ group of Lonnie Smith and worked with Brother Jack McDuff."),
                LifeEvent(year: "1976–79", text: "Toured with Woody Herman's big band, gaining broad experience and section work."),
                LifeEvent(year: "1981–91", text: "Became a fixture of the Mel Lewis Jazz Orchestra and worked with Paul Motian and Elvin Jones in New York."),
                LifeEvent(year: "1991", text: "Signed to Blue Note and released Landmarks, beginning a long run of acclaimed, varied albums."),
                LifeEvent(year: "1994–2000", text: "Quartets, the large-ensemble Rush Hour and Tenor Legacy showed his command of tradition and freedom."),
                LifeEvent(year: "2008", text: "Formed the cooperative quintet Us Five with a two-drummer rhythm section, exploring groove and open forms."),
                LifeEvent(year: "2016", text: "Named an NEA Jazz Master, confirming his stature as a leading modern saxophonist."),
                LifeEvent(year: "present", text: "Continues to record and tour widely, including duo and trio projects and work as an educator.")
            ],
            styleText: "Lovano has a big, warm, slightly breathy tenor tone and a loose, flowing style that blends the heritage of Coltrane, Rollins and free jazz with his own conversational phrasing. He plays many lesser-known horns and uses open, flexible forms, often with an element of spontaneity and risk. His music feels both grounded in tradition and open to the avant-garde.",
            works: [
                "Landmarks (1990)",
                "Rush Hour (1995)",
                "Tenor Legacy (1993)",
                "Streams of Expression (2006)",
                "Folk Art (2009)",
                "Bird Songs (2011)"
            ],
            historyText: "Joe Lovano is one of the most complete and adventurous saxophonists of his generation, able to speak the full jazz language from swing to free improvisation in his own warm voice. His wide-ranging records and collaborative groups have made him a central figure in contemporary jazz, and his NEA honor recognized both his mastery and his openness."
        )
    }

    // MARK: Rich Perry

    private static var richPerry: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .richPerry,
            displayName: "Rich Perry",
            instrumentGroup: "Tenor Sax",
            avatarImageName: "RichPerry",
            photoImageName: nil,
            photoCredit: "No public-domain or open-licensed photograph is available; the app's illustrated avatar is shown.",
            lifespan: "July 22, 1955 – present",
            birthPlace: "Cleveland, Ohio, U.S.",
            summary: "Rich Perry is a tenor saxophonist admired among musicians for his fluid, lyrical, modern improvising and his long tenure in the Vanguard Jazz Orchestra and Maria Schneider Orchestra. After early work with the Thad Jones–Mel Lewis band, he built a large catalog on the SteepleChase label while teaching at William Paterson University.",
            timeline: [
                LifeEvent(year: "1955", text: "Born July 22 in Cleveland, Ohio. He attended Bowling Green State University for a year before moving to New York."),
                LifeEvent(year: "1975", text: "Toured with the Glenn Miller Orchestra, gaining professional big-band experience."),
                LifeEvent(year: "1976", text: "Joined the Thad Jones–Mel Lewis Orchestra, the celebrated New York big band later known as the Vanguard Jazz Orchestra."),
                LifeEvent(year: "1977", text: "Became a tenor soloist with the band, beginning a long association interrupted only briefly in the early 1980s."),
                LifeEvent(year: "1991", text: "Became a featured soloist with the Maria Schneider Orchestra, a role he has held for decades."),
                LifeEvent(year: "1993", text: "Began a long series of albums as a leader for SteepleChase Records, working with top New York rhythm sections."),
                LifeEvent(year: "2000s", text: "Joined the jazz faculty at William Paterson University and continued recording prolifically."),
                LifeEvent(year: "present", text: "Remains a member of the Vanguard and Maria Schneider orchestras and a quietly influential modern tenor voice.")
            ],
            styleText: "Perry plays with a smooth, clear, even tone and long, flowing, modern lines that favor melodic invention over raw power. His phrasing is subtle and sophisticated, with advanced harmonic awareness and a relaxed, unhurried swing. He is a musician's musician — understated, consistent and free of cliché, in the lineage of cool and lyrical tenor playing.",
            works: [
                "To Start Again (1993)",
                "Beautiful Love (1994)",
                "Hearsay (1996)",
                "Mood (2002)",
                "Everything Happens (2006)",
                "Maria Schneider Orchestra, Data Lords (2020)"
            ],
            historyText: "Rich Perry represents the refined, lyrical side of modern jazz tenor, his artistry nurtured within two of America's finest big bands and documented on a long series of SteepleChase records. Though little known to the general public, he is deeply respected by peers and students and embodies the high craft of the contemporary New York scene."
        )
    }

    // MARK: Lee Morgan

    private static var leeMorgan: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .LeeMorgan,
            displayName: "Lee Morgan",
            instrumentGroup: "Trumpet",
            avatarImageName: "LeeMorgan",
            photoImageName: "LeeMorganPhoto",
            photoCredit: "Photo: Herbert Behrens / Anefo, 1968. Licensed CC BY-SA 3.0 NL via Wikimedia Commons.",
            lifespan: "July 10, 1938 – February 19, 1972",
            birthPlace: "Philadelphia, Pennsylvania, U.S.",
            summary: "Lee Morgan was a fiery, blues-drenched trumpeter and a central figure of hard bop and soul jazz. A teenage prodigy who became a Blue Note star, he reached a huge audience with the infectious The Sidewinder and made many celebrated records before his life ended in a shooting at age 33.",
            timeline: [
                LifeEvent(year: "1938", text: "Born July 10 in Philadelphia, Pennsylvania. He was a gifted student who took up the trumpet young and developed quickly."),
                LifeEvent(year: "1956", text: "Joined Dizzy Gillespie's big band at age 18, gaining early exposure and refining his bright, brassy style."),
                LifeEvent(year: "1957", text: "Began recording as a leader for Blue Note and soon joined Art Blakey's Jazz Messengers."),
                LifeEvent(year: "1958–61", text: "Became a featured Messengers soloist and recorded his own albums, including the melodic Ceora."),
                LifeEvent(year: "1963", text: "The Sidewinder, with its driving boogaloo groove, became a surprise hit and one of Blue Note's best-selling records."),
                LifeEvent(year: "1964–66", text: "Recorded Search for the New Land, Cornbread and other admired albums, leading his own groups."),
                LifeEvent(year: "late 1960s", text: "After personal struggles he returned with strong, groove-oriented records and a re-formed band."),
                LifeEvent(year: "1972", text: "Shot and killed by a companion on February 19 at the New York club Slugs', aged 33, at the height of his powers.")
            ],
            styleText: "Morgan had a bright, piercing, brassy tone and a driving, blues-soaked style built on the Clifford Brown tradition but with earthy soul and boogaloo grooves. His lines were crisp and swinging, with strong high notes and call-and-response phrasing. He could play tender ballads but was at his best on grooving, up-tempo blues and catchy, danceable themes.",
            works: [
                "The Sidewinder (1963)",
                "Ceora (1965)",
                "Search for the New Land (1964)",
                "Cornbread (1967)",
                "A Night in Tunisia, with Blakey (1958)",
                "The Rumproller (1966)"
            ],
            historyText: "Lee Morgan was one of the great hard bop trumpeters and a defining voice of Blue Note soul jazz, his Sidewinder helping shape the groove music that fed into funk. His tragic early death cut short a major career, but his many records and blues-driven, swinging style remain hugely influential and popular."
        )
    }

    // MARK: Freddie Hubbard

    private static var freddieHubbard: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .freddieHubbard,
            displayName: "Freddie Hubbard",
            instrumentGroup: "Trumpet",
            avatarImageName: "FreddieHubbard",
            photoImageName: "FreddieHubbardPhoto",
            photoCredit: "Photo: Tom Marcello, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "April 7, 1938 – December 29, 2008",
            birthPlace: "Indianapolis, Indiana, U.S.",
            summary: "Freddie Hubbard was a trumpeter of dazzling technique and range who moved from hard bop and the avant-garde to Grammy-winning fusion. His blazing, confident playing made him a natural successor to Clifford Brown and a first-call sideman on landmark 1960s records before lip problems later limited his career.",
            timeline: [
                LifeEvent(year: "1938", text: "Born Frederick Dewayne Hubbard on April 7 in Indianapolis, where he studied music and developed a strong technique."),
                LifeEvent(year: "1960", text: "Moved to New York and debuted with Open Sesame, quickly joining the circle of leading modern players."),
                LifeEvent(year: "1961", text: "Recorded Ready for Freddie and played on Ornette Coleman's Free Jazz and later Coltrane's Ascension."),
                LifeEvent(year: "1961–64", text: "Joined Art Blakey's Jazz Messengers and made Hub-Tones, building his hard bop reputation."),
                LifeEvent(year: "1970", text: "Red Clay became a fusion-era classic, blending hard bop with electric grooves and funk."),
                LifeEvent(year: "1972", text: "First Light won a Grammy and marked his popular, orchestral fusion period with CTI Records."),
                LifeEvent(year: "1980s", text: "Returned to acoustic jazz with the V.S.O.P. quintet and other groups, but an embouchure injury increasingly hampered him."),
                LifeEvent(year: "2006", text: "Received a NEA Jazz Masters award in recognition of his influential career."),
                LifeEvent(year: "2008", text: "Died on December 29 in Sherman Oaks, California, aged 70, leaving a legacy of technical brilliance.")
            ],
            styleText: "Hubbard had a powerful, ringing tone and extraordinary range and speed, playing rapid-fire lines with confident high-note attacks and a strong blues feeling. He moved easily between hard bop, free jazz and electric fusion, often using dramatic phrasing and bold articulation. His early work balances fire with melody; his later records showcase groove and warmth.",
            works: [
                "Open Sesame (1960)",
                "Ready for Freddie (1961)",
                "Hub-Tones (1962)",
                "Red Clay (1970)",
                "First Light (1971)",
                "Straight Life (1970)"
            ],
            historyText: "Freddie Hubbard was the most technically commanding trumpeter of his generation, bridging hard bop, the avant-garde and fusion on a series of landmark records. His influence on later trumpeters' range and ambition is enormous, and his early Blue Note and CTI albums remain benchmarks of modern jazz trumpet."
        )
    }

    // MARK: Art Farmer

    private static var artFarmer: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .artFarmer,
            displayName: "Art Farmer",
            instrumentGroup: "Trumpet",
            avatarImageName: "ArtFarmer",
            photoImageName: "ArtFarmerPhoto",
            photoCredit: "Photo: vernon.hyde, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "August 21, 1928 – October 4, 1999",
            birthPlace: "Council Bluffs, Iowa, U.S.",
            summary: "Art Farmer was a trumpeter and flugelhornist whose warm, lyrical, refined playing made him a master of cool-toned hard bop. He helped establish the flugelhorn as a jazz solo instrument, co-led the popular Jazztet, and spent many years in Europe, admired for his impeccable taste and melodic invention.",
            timeline: [
                LifeEvent(year: "1928", text: "Born August 21 in Council Bluffs, Iowa, and raised in Phoenix, Arizona. He and his twin brother, bassist Addison, both became musicians."),
                LifeEvent(year: "1940s", text: "Moved to Los Angeles and worked with bands, developing a smooth, lyrical approach distinct from the brassy bebop style."),
                LifeEvent(year: "1952", text: "Farmer's Market became an early showcase of his clean, melodic playing."),
                LifeEvent(year: "1950s", text: "Worked with Horace Silver and Gigi Gryce and led his own sessions in New York."),
                LifeEvent(year: "1959–62", text: "Co-founded the Jazztet with Benny Golson, recording the popular Killer Joe and other polished hard bop."),
                LifeEvent(year: "1960s", text: "Increasingly adopted the warmer flugelhorn, helping make it a respected solo voice rather than a section instrument."),
                LifeEvent(year: "1968", text: "Settled in Vienna, Austria, working across Europe and later helping design a hybrid instrument called the flumpet."),
                LifeEvent(year: "1980s–90s", text: "Recorded lyrical albums such as Blame It on My Youth and continued touring internationally."),
                LifeEvent(year: "1999", text: "Died on October 4 in New York City, aged 71, remembered as a master of warmth and taste.")
            ],
            styleText: "Farmer favored a soft, rounded, mellow tone, especially on the flugelhorn, and played flowing, lyrical lines with subtle phrasing and little harshness. His style was introspective and melodic, with precise articulation and a relaxed swing. He valued beauty and logic over high-note displays, making him a quiet influence on lyrical trumpeters.",
            works: [
                "Farmer's Market (1956)",
                "Killer Joe, with the Jazztet (1960)",
                "Blame It on My Youth (1988)",
                "The Jazztet (1960)",
                "Modern Art (1958)",
                "The Company I Keep (1994)"
            ],
            historyText: "Art Farmer was a pioneer of the flugelhorn and a model of lyrical, tasteful jazz, his polished hard bop and long European career setting him apart from the era's brassy virtuosos. The Jazztet and his warm recordings remain influential, and he helped broaden the trumpet family's expressive range."
        )
    }

    // MARK: Woody Shaw

    private static var woodyShaw: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .woodyShaw,
            displayName: "Woody Shaw",
            instrumentGroup: "Trumpet",
            avatarImageName: "WoodyShaw",
            photoImageName: "WoodyShawPhoto",
            photoCredit: "Photo: Tom Marcello, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "December 24, 1944 – May 10, 1989",
            birthPlace: "Laurinburg, North Carolina, U.S.",
            summary: "Woody Shaw was a trumpeter and composer whose advanced technique, wide-interval lines and modal harmonies made him one of the most innovative modern jazz trumpeters. A collaborator of Eric Dolphy and many avant-garde leaders, he led admired bands in the 1970s and strongly influenced the next generation of players.",
            timeline: [
                LifeEvent(year: "1944", text: "Born December 24 in Laurinburg, North Carolina, and raised in Newark, New Jersey. He began trumpet as a child and developed rapidly."),
                LifeEvent(year: "1963", text: "Joined Eric Dolphy's group, a formative experience that connected him to the avant-garde; Dolphy's death cut the band short."),
                LifeEvent(year: "1960s", text: "Worked with Horace Silver, Max Roach and Art Blakey and developed his distinctive wide-interval, modal style."),
                LifeEvent(year: "1970", text: "Blackstone Legacy, his debut as a leader, announced his politically and harmonically adventurous music."),
                LifeEvent(year: "1975", text: "The Moontrane and other records showcased his compositions and his working quintet."),
                LifeEvent(year: "1978", text: "Rosewood, with a larger ensemble, was widely praised and brought him greater recognition."),
                LifeEvent(year: "1980s", text: "Recorded Stepping Stones and worked with the Tony Williams Quintet, but health and personal problems grew."),
                LifeEvent(year: "1989", text: "Died on May 10 in New York City, aged 44, after a subway accident compounded by failing health.")
            ],
            styleText: "Shaw expanded trumpet technique with wide, angular intervals, modal scales and complex harmonies, playing lines that leaped across the horn rather than moving stepwise. His tone was clear and strong, his phrasing intellectual and intense, and he often used unusual meters and vamps. He balanced free-jazz daring with precise structure and a strong blues core.",
            works: [
                "Blackstone Legacy (1970)",
                "The Moontrane (1975)",
                "Rosewood (1978)",
                "Stepping Stones (1978)",
                "United (1981)",
                "Night Music (1982)"
            ],
            historyText: "Woody Shaw was a major innovator of modern jazz trumpet, his interval-based, modal vocabulary influencing Wynton Marsalis, Terence Stafford and many others. Though he never found wide fame, his advanced compositions and technique made him a musician's musician and a key link between the 1960s avant-garde and the neo-traditional movement."
        )
    }

    // MARK: Kenny Dorham

    private static var kennyDorham: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .kennyDorham,
            displayName: "Kenny Dorham",
            instrumentGroup: "Trumpet",
            avatarImageName: "KennyDorham",
            photoImageName: "KennyDorhamPhoto",
            photoCredit: "Photo: Fred Gretsch Mfg. Co. publicity. Public domain via Wikimedia Commons.",
            lifespan: "August 30, 1924 – December 5, 1972",
            birthPlace: "Fairfield, Texas, U.S.",
            summary: "Kenny Dorham was a trumpeter, vocalist and composer whose warm, lyrical, blues-based playing made him a respected but underrated bebop and hard bop figure. He worked with Parker and Gillespie, led his own groups and wrote enduring tunes such as Blue Bossa, later earning recognition as a subtle master of the instrument.",
            timeline: [
                LifeEvent(year: "1924", text: "Born McKinley Howard Dorham on August 30 in Fairfield, Texas, and raised in a musical family."),
                LifeEvent(year: "1945", text: "Joined Billy Eckstine's modern big band and then worked closely with Charlie Parker, appearing on key bebop recordings."),
                LifeEvent(year: "1948–49", text: "Toured with Dizzy Gillespie and briefly led the group that became the Jazz Messengers."),
                LifeEvent(year: "1955", text: "The Afro-Cuban album blended bebop with Latin rhythms and showcased his composing."),
                LifeEvent(year: "1959", text: "Quiet Kenny displayed his warm, lyrical tone and melodic ballad playing."),
                LifeEvent(year: "1961", text: "Wrote Blue Bossa for Joe Henderson's debut, a tune that became one of the most played jazz standards."),
                LifeEvent(year: "1963", text: "Una Mas, a grooving soul-jazz record, became one of his best-known albums."),
                LifeEvent(year: "1972", text: "Died of kidney disease on December 5 in New York City, aged 48, his reputation later rising as his records were reissued.")
            ],
            styleText: "Dorham had a soft, rounded, slightly dry tone and a melodic, lyrical style that favored blues and Latin phrasing over high-note fireworks. His lines were singing and unhurried, with subtle bends and a relaxed swing, and he occasionally sang. As a composer he wrote inviting, harmonically clear melodies that other musicians loved to play.",
            works: [
                "'Round About Midnight at the Cafe Bohemia (1956)",
                "Afro-Cuban (1955)",
                "Quiet Kenny (1959)",
                "Blue Bossa (1961)",
                "Una Mas (1963)",
                "Whistle Stop (1961)"
            ],
            historyText: "Kenny Dorham was a foundational bebop trumpeter and a gifted composer whose Blue Bossa and other tunes became standards, even as his own fame lagged behind his peers. His warm, lyrical records have been rediscovered and praised, and he is now recognized as a subtle, influential voice connecting Parker-era bebop to hard bop."
        )
    }

    // MARK: Roy Hargrove

    private static var royHargrove: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .royHargrove,
            displayName: "Roy Hargrove",
            instrumentGroup: "Trumpet",
            avatarImageName: "RoyHargrove",
            photoImageName: "RoyHargrovePhoto",
            photoCredit: "Photo: Ice Boy Tell, licensed CC BY-SA 4.0 via Wikimedia Commons.",
            lifespan: "October 16, 1969 – November 2, 2018",
            birthPlace: "Waco, Texas, U.S.",
            summary: "Roy Hargrove was a trumpeter and bandleader who moved from the young star of the 1990s hard bop revival to a pioneer of jazz-hip-hop and neo-soul through his group The RH Factor. With a warm, singing tone and two Grammy wins, he bridged straight-ahead jazz and modern Black popular music before his early death at 49.",
            timeline: [
                LifeEvent(year: "1969", text: "Born October 16 in Waco, Texas. He was discovered as a teenage prodigy and studied at the New School and Berklee."),
                LifeEvent(year: "1990", text: "Diamond in the Rough introduced him as a leading young voice of the hard bop revival."),
                LifeEvent(year: "1993–94", text: "With the Tenors of Our Time and other albums placed him at the center of the neo-traditional movement."),
                LifeEvent(year: "1997", text: "Habana, exploring Afro-Cuban jazz, won his first Grammy."),
                LifeEvent(year: "2002", text: "Directions in Music with Herbie Hancock and Michael Brecker won a second Grammy."),
                LifeEvent(year: "2003", text: "The RH Factor's Hard Groove blended jazz with hip-hop and neo-soul, and he recorded with D'Angelo and Erykah Badu."),
                LifeEvent(year: "2008", text: "Earfood returned to acoustic hard bop and featured the much-loved Strasbourg / St. Denis."),
                LifeEvent(year: "2018", text: "Died on November 2 in New York City from cardiac causes, aged 49, widely mourned across jazz and beyond.")
            ],
            styleText: "Hargrove had a bright but warm, vocal-like tone and a melodic style rooted in hard bop and the blues, with a sure swing and emotional directness. He could burn on bop and play tender ballads, then shift to groove-based hip-hop and Afro-Cuban music without losing his identity. His playing blended respect for tradition with a contemporary, youthful feel.",
            works: [
                "Diamond in the Rough (1990)",
                "With the Tenors of Our Time (1994)",
                "Habana (1997)",
                "Directions in Music (2002)",
                "Hard Groove (2003)",
                "Earfood / Strasbourg St. Denis (2008)"
            ],
            historyText: "Roy Hargrove was a key figure in keeping hard bop alive among his generation while boldly connecting it to hip-hop, neo-soul and Afro-Cuban music. His Grammy-winning range and collaborations with popular artists expanded jazz's audience, and his warm, accessible playing made him one of the most admired trumpeters of his time."
        )
    }

    // MARK: Blue Mitchell

    private static var blueMitchell: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .blueMitchell,
            displayName: "Blue Mitchell",
            instrumentGroup: "Trumpet",
            avatarImageName: "BlueMitchell",
            photoImageName: "BlueMitchellPhoto",
            photoCredit: "Photo: Wim van Rossem / Anefo, 1966. CC0 via Wikimedia Commons.",
            lifespan: "March 13, 1930 – May 21, 1979",
            birthPlace: "Miami, Florida, U.S.",
            summary: "Richard \"Blue\" Mitchell was a warm-toned trumpeter whose soulful, blues-based playing made him a featured voice of the Horace Silver band and a respected Blue Note leader. He later moved toward funk and groove jazz and became a busy studio and touring musician before his death from cancer at 49.",
            timeline: [
                LifeEvent(year: "1930", text: "Born Richard Allen Mitchell on March 13 in Miami, Florida. He picked up the trumpet in high school and developed a smooth style."),
                LifeEvent(year: "1950s", text: "Toured with rhythm-and-blues shows and jazz groups, including a stint with Earl Bostic."),
                LifeEvent(year: "1958–64", text: "Joined Horace Silver's quintet, where his warm solos helped define the soul-jazz sound."),
                LifeEvent(year: "1964", text: "The Thing to Do, his first Blue Note album as a leader, included the catchy Fungii Mama."),
                LifeEvent(year: "1960s", text: "Recorded Blue's Moods and Down with It and led his own quintets after leaving Silver."),
                LifeEvent(year: "1970s", text: "Worked with funk and fusion groups and became a reliable session player on the West Coast."),
                LifeEvent(year: "1979", text: "Died of cancer on May 21 in Los Angeles, aged 49, leaving a catalog of soulful, swinging records.")
            ],
            styleText: "Mitchell had a smooth, warm, mellow tone and a relaxed, blues-soaked style in the soul-jazz mainstream, with clean melodic lines and a gentle swing. He avoided aggressive high-note displays in favor of lyrical, singing phrases and grooving rhythms. His later work emphasized funk grooves and repeated melodic figures.",
            works: [
                "The Thing to Do (1964)",
                "Fungii Mama (1964)",
                "Blue's Moods (1960)",
                "Down with It (1965)",
                "Step Lightly (1963)",
                "Boss Horn (1966)"
            ],
            historyText: "Blue Mitchell was a dependable, warm-toned trumpeter central to Horace Silver's soul-jazz success and a steady Blue Note leader. His blues-based, melodic playing and later funk records made him a quiet influence on groove jazz, and his accessible style keeps his albums favorites among hard bop and soul-jazz listeners."
        )
    }

    // MARK: Chet Baker

    private static var chetBaker: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .chetBaker,
            displayName: "Chet Baker",
            instrumentGroup: "Trumpet",
            avatarImageName: "ChetBaker",
            photoImageName: "ChetBakerPhoto",
            photoCredit: "Photo: Joe Glaser Associated Booking publicity. Public domain via Wikimedia Commons.",
            lifespan: "December 23, 1929 – May 13, 1988",
            birthPlace: "Yale, Oklahoma, U.S.",
            summary: "Chet Baker was a trumpeter and vocalist whose fragile, lyrical, cool-toned playing and matinee-idol looks made him a jazz icon of the 1950s. After a violent loss of his teeth and years of addiction, he rebuilt his career in Europe and became a symbol of both romantic beauty and self-destructive genius.",
            timeline: [
                LifeEvent(year: "1929", text: "Born Chesney Henry Baker Jr. on December 23 in Yale, Oklahoma, and raised in a musical family in California."),
                LifeEvent(year: "1952", text: "Joined the Gerry Mulligan Quartet, whose contrapuntal cool jazz and his hits such as My Funny Valentine made him famous."),
                LifeEvent(year: "1954", text: "Chet Baker Sings introduced his soft, intimate vocals and broadened his popular appeal."),
                LifeEvent(year: "1950s", text: "Led his own groups and won jazz polls, embodying the cool West Coast style and a romantic image."),
                LifeEvent(year: "1966", text: "A severe beating left his teeth damaged, ending his embouchure; he had to relearn the trumpet almost from scratch."),
                LifeEvent(year: "1970s", text: "Mounted a comeback based in Europe, recording prolifically with a darker, more mature, introspective style."),
                LifeEvent(year: "1988", text: "The documentary Let's Get Life celebrated his return; he died on May 13 after a fall from a hotel window in Amsterdam, aged 58.")
            ],
            styleText: "Baker played with a soft, clear, breathy tone and minimal vibrato, favoring slow tempos, long lyrical lines and a kind of vulnerable, restrained emotion. His phrasing was delicate and behind the beat, and his quiet vocals matched his trumpet. Later in Europe his sound grew darker and more economical, with poignant, spare melodic statements.",
            works: [
                "Gerry Mulligan Quartet (1952)",
                "My Funny Valentine (1952)",
                "Chet Baker Sings (1954)",
                "Almost Blue (1987)",
                "Let's Get Lost (1988 documentary)",
                "Chet (1959)"
            ],
            historyText: "Chet Baker was the defining cool-jazz trumpeter and a tragic romantic figure, his beautiful 1950s records and dramatic European comeback making him an enduring icon. His lyrical, understated approach influenced many later trumpeters, and his life became a cautionary tale inseparable from the fragile beauty of his music."
        )
    }

    // MARK: Miles Davis

    private static var milesDavis: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .milesDavis,
            displayName: "Miles Davis",
            instrumentGroup: "Trumpet",
            avatarImageName: "MilesDavis",
            photoImageName: "MilesDavisPhoto",
            photoCredit: "Photo: Tom Palumbo, licensed CC BY-SA 2.0 via Wikimedia Commons.",
            lifespan: "May 26, 1926 – September 28, 1991",
            birthPlace: "Alton, Illinois, U.S.",
            summary: "Miles Davis was a trumpeter, bandleader and composer whose restless reinvention placed him at the center of nearly every major jazz development for four decades — from bebop and cool jazz to hard bop, modal jazz, fusion and electric funk. Kind of Blue and Bitches Brew are among the most influential albums in the history of music.",
            timeline: [
                LifeEvent(year: "1926", text: "Born May 26 in Alton, Illinois, and raised in East St. Louis. He took up the trumpet as a boy with a clean, controlled style."),
                LifeEvent(year: "1945", text: "Moved to New York, ostensibly to study at Juilliard, but sought out Charlie Parker and the bebop scene."),
                LifeEvent(year: "1949–50", text: "The Birth of the Cool sessions helped launch cool jazz with their arranged, softer ensemble sound."),
                LifeEvent(year: "1954–56", text: "Overcame addiction and signed with Columbia, recording the relaxed Walkin' and adopting the Harmon mute."),
                LifeEvent(year: "1955–58", text: "Led his first great quintet with Coltrane, Red Garland, Paul Chambers and Philly Joe Jones."),
                LifeEvent(year: "1959", text: "Kind of Blue, built on modal scales rather than chord changes, became the best-selling jazz album of all time."),
                LifeEvent(year: "1964–68", text: "The second great quintet with Shorter, Hancock, Carter and Williams pushed toward freedom and new forms."),
                LifeEvent(year: "1970", text: "Bitches Brew and In a Silent Way launched jazz-rock fusion and electric music to a young rock audience."),
                LifeEvent(year: "1975–80", text: "Retired amid health and drug problems, then returned with new bands and funk, pop and hip-hop-influenced styles."),
                LifeEvent(year: "1986", text: "Tutu and later albums blended jazz with synthesizers and grooves, keeping him current into the 1980s."),
                LifeEvent(year: "1991", text: "Died on September 28 in Santa Monica, California, aged 65, mourned worldwide as a towering cultural figure.")
            ],
            styleText: "Davis favored a spare, melodic, \"less is more\" approach rather than fast bebop runs, using a Harmon mute for an intimate, vocal sound and leaving strategic space. His tone was clear and expressive, his phrasing often behind the beat. As a leader he kept changing his musicians and language, using simple vamps and modal grooves in later years and letting the band build around rhythm.",
            works: [
                "Birth of the Cool (1950)",
                "Kind of Blue (1959)",
                "So What (1959)",
                "In a Silent Way (1969)",
                "Bitches Brew (1970)",
                "Tutu (1986)"
            ],
            historyText: "Miles Davis was the most influential jazz musician of the post-war era, repeatedly steering the music into new territory and assembling the musicians who defined each style. His modal and fusion innovations reshaped jazz and reached into rock, funk and hip-hop, and his emphasis on space and tone changed trumpet playing forever."
        )
    }

    // MARK: Clifford Brown

    private static var cliffordBrown: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .cliffordBrown,
            displayName: "Clifford Brown",
            instrumentGroup: "Trumpet",
            avatarImageName: "CliffordBrown",
            photoImageName: "CliffordBrownPhoto",
            photoCredit: "Photo: Associated Booking Corporation publicity. Public domain via Wikimedia Commons.",
            lifespan: "October 30, 1930 – June 26, 1956",
            birthPlace: "Wilmington, Delaware, U.S.",
            summary: "Clifford \"Brownie\" Brown was a trumpeter of flawless technique, warm tone and joyful swing who, in a career of barely four years, became one of the most beloved and influential players in jazz. Co-leading a quintet with Max Roach and writing Joy Spring, he was a clean-living role model whose death in a car crash at 25 stunned the jazz world.",
            timeline: [
                LifeEvent(year: "1930", text: "Born October 30 in Wilmington, Delaware. He began trumpet in school and was encouraged by fellow trumpeter Fats Navarro."),
                LifeEvent(year: "1952", text: "After recovering from a serious car accident, he played with Tadd Dameron and made early recordings."),
                LifeEvent(year: "1953", text: "Toured Europe with Lionel Hampton and recorded with leading bebop musicians."),
                LifeEvent(year: "1954", text: "Co-founded the Clifford Brown–Max Roach Quintet, a model hard bop group, and recorded Joy Spring and Daahoud."),
                LifeEvent(year: "1955", text: "Study in Brown and the group's live sets displayed his perfect articulation even at breakneck tempos."),
                LifeEvent(year: "1956", text: "Died on June 26 in a late-night car crash on the Pennsylvania Turnpike, aged 25, along with pianist Richie Powell."),
                LifeEvent(year: "legacy", text: "His short, drug-free life and brilliant records made him an enduring inspiration and a benchmark for trumpet tone and technique.")
            ],
            styleText: "Brown had a full, warm, radiant tone and a flawless, even technique, playing rapid bebop lines with clean articulation and a bright, joyful swing. He combined the warmth of Fats Navarro with precise control and strong melodic logic, and his ballads were tender and singing. His solos felt effortless and optimistic, with none of the era's harshness.",
            works: [
                "Clifford Brown & Max Roach (1954)",
                "Joy Spring (1954)",
                "Daahoud (1954)",
                "Study in Brown (1955)",
                "Cherokee (1955)",
                "At Basin Street (1956)"
            ],
            historyText: "Clifford Brown's brief career set a new standard for trumpet technique, tone and clean living, and his joyful hard bop records influenced nearly every trumpeter who followed, including Lee Morgan and Freddie Hubbard. His early death became one of jazz's great losses, yet his small discography remains a cornerstone of the music."
        )
    }

    // MARK: J.J. Johnson

    private static var jjJohnson: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .jjJohnson,
            displayName: "J.J. Johnson",
            instrumentGroup: "Trombone",
            avatarImageName: "JJJohnson",
            photoImageName: "JJJohnsonPhoto",
            photoCredit: "Photo: public-domain press portrait, c. 1950s. Via Wikimedia Commons.",
            lifespan: "January 22, 1924 – February 4, 2001",
            birthPlace: "Indianapolis, Indiana, U.S.",
            summary: "J.J. Johnson was the trombonist who proved the slide instrument could speak the fast, precise language of bebop, becoming the most influential jazz trombonist of the modern era. He led popular groups, notably with Kai Winding, and later built a second career as a composer and arranger for records, films and television.",
            timeline: [
                LifeEvent(year: "1924", text: "Born James Louis Johnson on January 22 in Indianapolis, where he studied piano and then trombone."),
                LifeEvent(year: "1942–45", text: "Toured with Snookum Russell and Benny Carter, then joined Count Basie, absorbing the new bebop language."),
                LifeEvent(year: "late 1940s", text: "Worked with the bebop pioneers and developed a remarkably clean, agile technique on the difficult slide horn."),
                LifeEvent(year: "1953", text: "The Eminent Jay Jay Johnson, including his composition Lament, established his modern trombone style."),
                LifeEvent(year: "1954–56", text: "The Jay and Kai duo with Kai Winding became a popular attraction and showcased matched trombone virtuosity."),
                LifeEvent(year: "1960s", text: "Increasingly focused on composition and arranging, leading larger groups and writing for brass and strings."),
                LifeEvent(year: "1970s", text: "Moved to California and composed for film and television, including scores for crime and action productions."),
                LifeEvent(year: "1980s–90s", text: "Returned to active concert work and touring, recording well-received albums with modern rhythm sections."),
                LifeEvent(year: "2001", text: "Died on February 4 in Indianapolis, aged 77, after illness, leaving a foundational trombone legacy.")
            ],
            styleText: "Johnson brought unprecedented precision and speed to the trombone, delivering clean bebop lines with a smooth, warm tone and exact slide articulation that many thought impossible. He used subtle dynamics and a singing, lyrical approach rather than the instrument's usual slides and smears. As a composer he wrote harmonically rich, often Third Stream music blending jazz and classical forms.",
            works: [
                "The Eminent Jay Jay Johnson (1953)",
                "Lament (1954)",
                "Mad Be Bop (1956)",
                "Jay and Kai (1956)",
                "Poem for Brass (1957)",
                "The Total J.J. Johnson (1967)"
            ],
            historyText: "J.J. Johnson is the father of modern jazz trombone, his bebop technique and tone setting the standard that all later trombonists studied. His influential duo work and later composing and screen music extended his reach, and he remains the single most important figure in the instrument's transition from swing to modern jazz."
        )
    }

    // MARK: Bob Brookmeyer

    private static var bobBrookmeyer: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .bobBrookmeyer,
            displayName: "Bob Brookmeyer",
            instrumentGroup: "Trombone",
            avatarImageName: "BobBrookmeyer",
            photoImageName: "BobBrookmeyerPhoto",
            photoCredit: "Photo: Verve Records publicity. Public domain via Wikimedia Commons.",
            lifespan: "December 19, 1929 – December 15, 2011",
            birthPlace: "Kansas City, Missouri, U.S.",
            summary: "Bob Brookmeyer was a valve trombonist, composer and arranger whose witty, modern playing made him a central cool-jazz voice and a major big-band composer. Long associated with Gerry Mulligan and the Thad Jones–Mel Lewis band, he became an influential teacher and led adventurous large ensembles late in life.",
            timeline: [
                LifeEvent(year: "1929", text: "Born Robert Edward Brookmeyer on December 19 in Kansas City, Missouri, a cradle of swing and jazz."),
                LifeEvent(year: "1950s", text: "Worked as a pianist and valve trombonist in New York and developed a cool, harmonically modern style."),
                LifeEvent(year: "1952", text: "Joined the Gerry Mulligan Quartet, where his valve trombone took the front-line role in the celebrated piano-less group."),
                LifeEvent(year: "1950s–60s", text: "Recorded his own albums and worked with Stan Getz, Jim Hall and other cool-jazz leaders."),
                LifeEvent(year: "1965–68", text: "Became a composer and arranger for the Thad Jones–Mel Lewis Orchestra, helping define modern big-band writing."),
                LifeEvent(year: "1970s–80s", text: "After a period away, taught at the New England Conservatory and mentored younger composers."),
                LifeEvent(year: "1990s–2000s", text: "Led the New Art Orchestra in Europe and made ambitious albums such as Get Well Soon and Electricity."),
                LifeEvent(year: "2011", text: "Died on December 15 in New London, New Hampshire, aged 81, leaving a legacy as a composer's trombonist.")
            ],
            styleText: "Brookmeyer played the valve trombone with a warm, mellow, vocal-like tone and a spare, harmonically sophisticated style full of wit and unexpected turns. As a composer he used modern, sometimes dissonant harmony and rhythmic complexity in big-band works, moving well beyond cool jazz. His improvisation was thoughtful and conversational, with strong melodic logic.",
            works: [
                "The Bob Brookmeyer Quartet (1954)",
                "Open Country (1955)",
                "Gloomy Sunday (1958)",
                "Get Well Soon (1998)",
                "Electricity (2006)",
                "Spirit Music (2006)"
            ],
            historyText: "Bob Brookmeyer was the most important valve trombonist in jazz and a quietly influential big-band composer whose work linked cool jazz to modern orchestral writing. His teaching and late European ensembles spread his advanced ideas, and his long partnership with Mulligan remains a cornerstone of the West Coast cool tradition."
        )
    }

    // MARK: Bill Watrous

    private static var billWatrous: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .billWatrous,
            displayName: "Bill Watrous",
            instrumentGroup: "Trombone",
            avatarImageName: "BillWatrous",
            photoImageName: "BillWatrousPhoto",
            photoCredit: "Photo: John Dugan, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "June 8, 1939 – July 2, 2018",
            birthPlace: "Middletown, Connecticut, U.S.",
            summary: "Bill Watrous was a trombonist of astonishing technical command, especially in the high register, whose smooth, fluid playing made him one of the most admired trombone virtuosos of his generation. He led the big band Manhattan Wildlife Refuge and worked as a studio musician and educator for over fifty years.",
            timeline: [
                LifeEvent(year: "1939", text: "Born William Russell Watrous III on June 8 in Middletown, Connecticut, the son of a trombonist."),
                LifeEvent(year: "1960s", text: "Served in the Navy and became a busy New York studio and big-band trombonist, working with many leaders."),
                LifeEvent(year: "1970s", text: "Formed the big band Manhattan Wildlife Refuge, whose album The Tiger of San Pedro showcased his facility."),
                LifeEvent(year: "mid-1970s", text: "His records of this period displayed his warm tone and effortless high-register technique."),
                LifeEvent(year: "1980s–2000s", text: "Led small groups and big bands, taught at the University of Southern California and recorded steadily."),
                LifeEvent(year: "2018", text: "Died on July 2 in Los Angeles, aged 79, widely honored as a trombonist's trombonist.")
            ],
            styleText: "Watrous had a remarkably smooth, even, singing tone and a technique that made the most difficult high-register passages sound effortless, with clean legato and precise control. His style blended swing, bebop and warm ballad work, and he could improvise fast lines with a fluidity rare on the slide instrument. He valued beauty of sound and seamless phrasing.",
            works: [
                "Manhattan Wildlife Refuge (1974)",
                "The Tiger of San Pedro (1975)",
                "Space Available (1979)",
                "A Time for Love (1985)",
                "Bone Straight Ahead (1990)",
                "Live at the Blue Note (2000)"
            ],
            historyText: "Bill Watrous was among the most technically accomplished trombonists in jazz history, his high-register mastery and smooth phrasing setting a benchmark for later players. Through his big bands, studio work and teaching he kept the trombone tradition alive and expanding, and his recordings remain essential study material for the instrument."
        )
    }

    // MARK: Gerry Mulligan

    private static var gerryMulligan: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .gerryMulligan,
            displayName: "Gerry Mulligan",
            instrumentGroup: "Baritone Sax",
            avatarImageName: "GerryMulligan",
            photoImageName: "GerryMulliganPhoto",
            photoCredit: "Photo: William P. Gottlieb, c. 1946. Public domain via Library of Congress.",
            lifespan: "April 6, 1927 – January 20, 1996",
            birthPlace: "New York City, New York, U.S.",
            summary: "Gerry Mulligan was a baritone saxophonist, composer and arranger who made the large baritone a leading cool-jazz voice and helped create the Birth of the Cool sound. His piano-less quartet with Chet Baker and his later Concert Jazz Band made him a central figure of cool jazz, admired for his light, airy tone and contrapuntal writing.",
            timeline: [
                LifeEvent(year: "1927", text: "Born Gerald Joseph Mulligan on April 6 in Queens, New York. He began as an arranger and saxophonist while still a teenager."),
                LifeEvent(year: "1949–50", text: "Arranged and performed on Miles Davis' Birth of the Cool sessions, helping define the cool-jazz ensemble style."),
                LifeEvent(year: "1952", text: "Formed a piano-less quartet in Los Angeles with Chet Baker, whose interweaving lines and airy sound became a sensation."),
                LifeEvent(year: "1952–53", text: "Tunes such as Walkin' Shoes and Line for Lyons showcased his light baritone and melodic writing."),
                LifeEvent(year: "1954–57", text: "Worked with Bob Brookmeyer and led groups in New York, expanding his arranging and recording."),
                LifeEvent(year: "1960", text: "Founded the Concert Jazz Band, a big band devoted to his cool, contrapuntal compositions."),
                LifeEvent(year: "1960s–80s", text: "Collaborated widely, including a famous album with Thelonious Monk, and led big bands and small groups."),
                LifeEvent(year: "1996", text: "Died on January 20 in Darien, Connecticut, aged 68, leaving a legacy as the great cool baritone.")
            ],
            styleText: "Mulligan played the baritone with a surprisingly light, dry, airy tone and smooth, lyrical lines, avoiding the instrument's usual heaviness. His piano-less groups emphasized counterpoint and interweaving melodies between the horns, and his arranging used clear, classical-inspired voicings and space. His music was cool, melodic and unhurried, with a strong sense of ensemble balance.",
            works: [
                "Birth of the Cool (1950)",
                "Gerry Mulligan Quartet with Chet Baker (1952)",
                "Walkin' Shoes (1952)",
                "Line for Lyons (1952)",
                "The Concert Jazz Band (1960)",
                "Mulligan Meets Monk (1957)"
            ],
            historyText: "Gerry Mulligan was the defining baritone saxophonist of cool jazz and a gifted arranger whose Birth of the Cool and piano-less quartet changed the sound of modern jazz. His emphasis on counterpoint and lightness influenced both small groups and big bands, and he remains the most important figure on the baritone saxophone in the cool tradition."
        )
    }

    // MARK: Tom Harrell

    private static var tomHarrell: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .tomHarrell,
            displayName: "Tom Harrell",
            instrumentGroup: "Trumpet",
            avatarImageName: "TomHarrell",
            photoImageName: "TomHarrellPhoto",
            photoCredit: "Photo: Tom Beetz, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "June 16, 1946 – present",
            birthPlace: "Urbana, Illinois, U.S.",
            summary: "Tom Harrell is a trumpeter, flugelhornist and composer whose lyrical, harmonically refined playing and prolific writing have made him one of the most respected straight-ahead jazz musicians of his era. Despite living with schizophrenia, he has led acclaimed groups for decades and produced a large body of thoughtful, melodic music.",
            timeline: [
                LifeEvent(year: "1946", text: "Born June 16 in Urbana, Illinois, and raised in California. He began on trumpet and studied music at Stanford."),
                LifeEvent(year: "1969–70", text: "Toured with Kenton's big band, gaining valuable large-ensemble experience."),
                LifeEvent(year: "1973–77", text: "Worked with the Woody Herman band and developed his warm, lyrical style."),
                LifeEvent(year: "1983–89", text: "Joined Horace Silver's group, a key period in which his composing and playing matured."),
                LifeEvent(year: "late 1980s", text: "Began leading his own groups and recording a long series of albums, often featuring his original compositions."),
                LifeEvent(year: "1990s", text: "Albums such as Sail Away and Moon Alley established his reputation as a melodic composer and soloist."),
                LifeEvent(year: "2000s–2010s", text: "Recorded ambitious concept albums and worked with both small groups and big bands, managing his illness through disciplined routine."),
                LifeEvent(year: "present", text: "Continues to perform and record, widely admired for his pure tone and thoughtful, lyrical music.")
            ],
            styleText: "Harrell plays with a warm, clear, mellow tone and a lyrical, melodic style built on sophisticated harmony and a relaxed, singing swing. His lines are logical and unhurried, often with subtle flugelhorn warmth, and his compositions are melodic and well crafted with rich harmonic movement. He values beauty and coherence over technical display.",
            works: [
                "Sail Away (1989)",
                "Moon Alley (1985)",
                "Paradise (2001)",
                "The Art of Rhythm (1998)",
                "Trip (2014)",
                "Moving Picture (2017)"
            ],
            historyText: "Tom Harrell is one of the finest lyrical trumpeters and composers in contemporary jazz, his career all the more remarkable for his lifelong struggle with schizophrenia. His large, consistent body of work and disciplined artistry have made him a respected elder, and his melodic, harmonically rich music continues to influence younger players."
        )
    }

    // MARK: Nick Brignola

    private static var nickBrignola: MasterEncyclopediaEntry {
        MasterEncyclopediaEntry(
            algorithm: .nickBrignola,
            displayName: "Nick Brignola",
            instrumentGroup: "Baritone Sax",
            avatarImageName: "NickBrignola",
            photoImageName: "NickBrignolaPhoto",
            photoCredit: "Photo: KSMF Webmaster, licensed CC BY 2.0 via Wikimedia Commons.",
            lifespan: "July 17, 1936 – February 8, 2002",
            birthPlace: "Troy, New York, U.S.",
            summary: "Nick Brignola was a baritone saxophonist and multi-reed player whose powerful, agile, bebop-driven playing made him a popular figure on the East Coast jazz scene. Able to play the large baritone with the speed of an alto, he led his own groups for decades and was admired for his big tone, harmonic energy and tireless swinging.",
            timeline: [
                LifeEvent(year: "1936", text: "Born Nicholas Thomas Brignola on July 17 in Troy, New York. He showed early talent and studied at the Berklee School."),
                LifeEvent(year: "1950s", text: "Came to attention working with Gerry Mulligan and developed a virtuosic bebop style on the baritone."),
                LifeEvent(year: "1960s", text: "Worked with a range of groups and played multiple saxophones and flute, building a reputation as a strong soloist."),
                LifeEvent(year: "1977", text: "Baritone Madness became a signature album, pairing his energetic baritone with other leading players."),
                LifeEvent(year: "1980s–90s", text: "Led his own groups and recorded prolifically, often in trio and quartet settings, and toured internationally."),
                LifeEvent(year: "1990s", text: "Albums such as On a Clear Day and All Business showcased his enduring drive and technique."),
                LifeEvent(year: "2002", text: "Died of cancer on February 8 in Albany, New York, aged 65, remembered as a fiery baritone virtuoso.")
            ],
            styleText: "Brignola played the baritone with remarkable speed and agility, producing a big, robust, full-bodied tone while running bebop lines and double-time passages that the large horn rarely allows. His phrasing was energetic and harmonically adventurous, with a strong blues feeling and relentless swing. He could also play tender ballads but was best known for high-energy, hard-driving performances.",
            works: [
                "Baritone Madness (1977)",
                "L.A. Bound (1979)",
                "On a Clear Day (1981)",
                "The Flight of the Blue Bird (1987)",
                "All Business (1995)",
                "Live at Sweet Basil (1990)"
            ],
            historyText: "Nick Brignola was one of the most agile and powerful baritone saxophonists in modern jazz, proving the large instrument could match the bebop speed and energy of smaller horns. His long East Coast career and many recordings made him a favorite among baritone players, and his big, swinging sound keeps him a respected figure in the instrument's tradition."
        )
    }
}
