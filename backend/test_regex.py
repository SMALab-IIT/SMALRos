import re
pattern = r'[f]oxglove_bridge'
target = "pkill -9 -f '[f]oxglove_bridge'"
print(re.search(pattern, target))
