// Standalone reproduction of a leak in the Thread module (Jai beta 0.2.029):
// thread_deinit leaks the temporary storage that thread_init allocates.
//
// - thread_init allocates storage.data, but never sets storage.original_data
//   (Thread/primitives.jai). original_data is only set when the storage
//   overflows (add_new_page in Basic/Temporary_Storage_Paged_Alloc.jai).
// - thread_deinit calls reset_temporary_storage, which sets data = original_data
//   (so, null), and only then frees data.
//
// Build and run:  ./jai/bin/jai-macos bug.jai && ./bug
// The memory report shows 16,384 bytes leaked, allocated in thread_init.

#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Thread";

main :: () {
    thread: Thread;
    thread_init(*thread, (t: *Thread) -> s64 { return 0; });
    thread_start(*thread);
    thread_deinit(*thread); // Joins the thread, then tries to free its temporary storage

    report_memory_leaks();
}
