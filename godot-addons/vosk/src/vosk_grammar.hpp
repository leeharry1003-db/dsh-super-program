#pragma once

#include <string>

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

namespace vosk_util {

// Vosk's small en-us vocabulary is lowercase and punctuation-free. Candidate
// sentences written for display ("Good morning, what can I get for you") would
// otherwise have "Good" and "morning," silently dropped from the grammar.
// Normalize every phrase to lowercase words separated by single spaces.
// Brackets are kept so the special "[unk]" token still works.
inline String normalize_grammar_phrase(const String &p_phrase) {
	String lowered = p_phrase.to_lower();
	std::string out;
	out.reserve(static_cast<size_t>(lowered.length()));
	bool pending_space = false;
	for (int64_t i = 0; i < lowered.length(); i++) {
		const char32_t c = lowered.unicode_at(i);
		const bool keep = (c >= U'a' && c <= U'z') || (c >= U'0' && c <= U'9') || c == U'\'' || c == U'[' || c == U']';
		if (keep) {
			if (pending_space && !out.empty()) {
				out.push_back(' ');
			}
			pending_space = false;
			out.push_back(static_cast<char>(c));
		} else {
			pending_space = true;
		}
	}
	return String::utf8(out.c_str(), static_cast<int64_t>(out.size()));
}

// Parses a JSON array of candidate phrases, normalizes each phrase and returns
// the grammar JSON that is passed to vosk_recognizer_new_grm()/set_grm().
// Non-array or unparsable input is returned unchanged so Vosk can report it.
inline String normalize_grammar_json(const String &p_json) {
	Variant parsed = JSON::parse_string(p_json);
	if (parsed.get_type() != Variant::ARRAY) {
		return p_json;
	}
	Array input = parsed;
	Array output;
	for (int64_t i = 0; i < input.size(); i++) {
		Variant entry = input[i];
		if (entry.get_type() != Variant::STRING) {
			continue;
		}
		String phrase = entry;
		String normalized = normalize_grammar_phrase(phrase);
		if (!normalized.is_empty()) {
			output.push_back(normalized);
		}
	}
	if (output.is_empty()) {
		return p_json;
	}
	return JSON::stringify(output);
}

} // namespace vosk_util
