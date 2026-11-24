add_executable(tests
		tests.cpp
	)

add_dependencies(tests relion_lib)
target_link_libraries(tests relion_lib)
target_link_libraries(tests ${FFTW_LIBRARIES})
target_link_libraries(tests ${TIFF_LIBRARIES})

set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++17")

include_directories(tests PRIVATE ${CMAKE_SOURCE_DIR} ${CMAKE_SOURCE_DIR}/tests)
include_directories(tests PRIVATE ${FFTW_INCLUDES})

find_package(OpenMP)
if (OPENMP_FOUND)
	set (CMAKE_C_FLAGS "${CMAKE_C_FLAGS} ${OpenMP_C_FLAGS}")
	set (CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} ${OpenMP_CXX_FLAGS}")
	set (CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} ${OpenMP_EXE_LINKER_FLAGS}")
endif()

add_executable(fourier_readback_host_test fourier_readback_host.cpp)
add_test(NAME fourier_readback_host COMMAND fourier_readback_host_test)

if (CUDA)
    find_package(Threads REQUIRED)
    add_executable(fourier_readback_cuda_test fourier_readback_cuda.cpp)
    target_link_libraries(fourier_readback_cuda_test PRIVATE CUDA::cudart Threads::Threads)
    add_test(NAME fourier_readback_config COMMAND fourier_readback_cuda_test --config-only)
    add_test(NAME fourier_readback_cuda COMMAND fourier_readback_cuda_test)
    set_tests_properties(fourier_readback_cuda PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 45)

	add_executable(coarse_diff2_workspace_test coarse_diff2_workspace.cu
		${CMAKE_SOURCE_DIR}/src/error.cpp ${CMAKE_BINARY_DIR}/macros.cpp)
	target_include_directories(coarse_diff2_workspace_test PRIVATE ${CMAKE_SOURCE_DIR})
	add_test(NAME coarse_diff2_workspace_reuse COMMAND coarse_diff2_workspace_test)
	add_test(NAME coarse_diff2_workspace_opt_out COMMAND coarse_diff2_workspace_test disabled)
	set_tests_properties(coarse_diff2_workspace_reuse PROPERTIES
		ENVIRONMENT "RELION_Q5_COARSE_WORKSPACE=1" SKIP_RETURN_CODE 77)
	set_tests_properties(coarse_diff2_workspace_opt_out PROPERTIES
		ENVIRONMENT "RELION_Q5_COARSE_WORKSPACE=0" SKIP_RETURN_CODE 77)
endif()
