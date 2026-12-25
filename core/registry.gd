## Every .gd file in a folder is an entry, named after the file.

static func scan(dir: String) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir):
		f = f.trim_suffix(".remap")
		if f.ends_with(".gd") or f.ends_with(".gdc"):
			out[f.get_basename()] = load(dir.path_join(f))
	return out
