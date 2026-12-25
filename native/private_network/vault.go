package main

import (
	"encoding/json"
	"sync"
	"tailscale.com/ipn"
)

// vaultStore is backed by the encrypted Flutter credential vault. The initial
// snapshot travels with enrollment. The client polls for subsequent rotations.
type vaultStore struct {
	mu       sync.Mutex
	values   map[ipn.StateKey][]byte
	revision uint64
}

func (v *vaultStore) ReadState(k ipn.StateKey) ([]byte, error) {
	v.mu.Lock()
	defer v.mu.Unlock()
	b, ok := v.values[k]
	if !ok {
		return nil, ipn.ErrStateNotExist
	}
	return append([]byte(nil), b...), nil
}
func (v *vaultStore) WriteState(k ipn.StateKey, b []byte) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.values == nil {
		v.values = make(map[ipn.StateKey][]byte)
	}
	if b == nil {
		delete(v.values, k)
	} else {
		v.values[k] = append([]byte{}, b...)
	}
	v.revision++
	return nil
}
func (v *vaultStore) LoadFromJSON(data []byte) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	return json.Unmarshal(data, &v.values)
}
func (v *vaultStore) snapshot() result {
	v.mu.Lock()
	defer v.mu.Unlock()
	b, _ := json.Marshal(v.values)
	return result{"state": string(b), "revision": v.revision}
}
