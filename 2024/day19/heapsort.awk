# MIN HEAP
# @heap
#   An array. Index 0 contains the number of elements in the heap.
#   ("" is treated as 0, so you can use an empty array)
# @item
#   The item to push onto the heap.
function heap_push(heap, item, length, child1, child2) {
    length = ++heap[0]
    heap[length] = item
        
}