def slot(key, size):
    h = hash(key)
    return h % size
