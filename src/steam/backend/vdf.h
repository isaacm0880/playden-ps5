#pragma once

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace playden::steam {

inline constexpr std::size_t kMaxVdfBytes = 16 * 1024 * 1024;
inline constexpr std::size_t kMaxVdfDepth = 64;
inline constexpr std::size_t kMaxVdfNodes = 1'000'000;

// Valve text KeyValues node: either a string value or an ordered list of children.
struct VdfNode {
  struct Entry;
  bool is_dict = false;
  std::string value;
  std::vector<Entry> children;

  // ASCII case-insensitive lookup of the first matching child. Null for string nodes.
  const VdfNode* Find(std::string_view key) const;
  // String value of a child; nullopt when missing or when the child is a dict.
  std::optional<std::string_view> String(std::string_view key) const;
  // Child string value parsed fully as an unsigned decimal u64.
  std::optional<std::uint64_t> Uint64(std::string_view key) const;
};

// Define the vector element after the node is complete. Instantiating std::pair
// with VdfNode while it is incomplete recurses into type traits on newer libstdc++.
struct VdfNode::Entry {
  std::string first;
  VdfNode second;

  Entry() = default;
  Entry(std::string key, VdfNode child) : first(std::move(key)), second(std::move(child)) {}
};

// Parses text VDF. The root is a dict of the top-level pairs. Callers strip trailing NULs;
// any NUL left in the text is an error, as are malformed input and exceeding the size, depth
// or node caps.
std::optional<VdfNode> ParseVdf(std::string_view text);

}  // namespace playden::steam
