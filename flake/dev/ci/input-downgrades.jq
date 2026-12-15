# Input: the base flake.lock. $new[0]: the updated flake.lock.
# Output: a JSON array with one entry per input path whose lastModified went
# backwards, for direct inputs (`nixpkgs`) and the inputs' own pinned inputs
# (`nur/nixpkgs`). Inputs that follow another are skipped.

def modified:
  . as $lock
  | def from($node; $path):
      ($lock.nodes[$node].inputs // {}) | to_entries[] | select(.value | type == "string")
      | ($path + [.key]) as $p
      | {key: ($p | join("/")), value: $lock.nodes[.value].locked.lastModified}, from(.value; $p);
    [from($lock.root; [])] | from_entries;

(modified) as $old
| ($new[0] | modified) as $new
| [$old | to_entries[]
   | select(.value != null and $new[.key] != null and $new[.key] < .value)
   | {path: .key, direct: (.key | contains("/") | not), old: (.value | todate), new: ($new[.key] | todate)}]
