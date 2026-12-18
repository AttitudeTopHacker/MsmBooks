-- Optional sample seed data for testing (glossary words can be seeded directly).
-- Note: Books require an owner_id from auth.users; create a book from the Creator tab after signing in with Google,
-- or import the built-in sample JSON directly inside the app's Creator -> Add Pages screen.

SELECT public.upsert_word_meanings('[
  {"word": "ख़ामोश", "search_key": "खामोश", "is_phrase": false, "related_words": ["शांत", "चुपचाप", "सन्नाटा"]},
  {"word": "बूँदा बांदी", "search_key": "बूँदा बांदी", "is_phrase": true, "related_words": ["हल्की बारिश", "फुहार", "रिमझिम"]},
  {"word": "बे चैनी", "search_key": "बे चैनी", "is_phrase": true, "related_words": ["घबराहट", "अधीरता", "व्याकुलता"]},
  {"word": "ज़िंदगी", "search_key": "जिंदगी", "is_phrase": false, "related_words": ["जीवन", "हयात", "ज़िंदगानी"]},
  {"word": "मुंतज़िर", "search_key": "मुंतजिर", "is_phrase": false, "related_words": ["प्रतीक्षारत", "इंतज़ार करने वाला", "राह देखने वाला"]}
]'::jsonb);
