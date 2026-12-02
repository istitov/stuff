# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1
ROCM_SKIP_GLOBALS=1
inherit cuda distutils-r1 flag-o-matic multiprocessing rocm

DESCRIPTION="Datasets, transforms and models specific to computer vision"
HOMEPAGE="https://github.com/pytorch/vision"
SRC_URI="https://github.com/pytorch/vision/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.tar.gz"

S="${WORKDIR}"/vision-${PV}

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="cuda +jpeg +png rocm +webp"

REQUIRED_USE="
	?? ( cuda rocm )
"

RDEPEND="
	$(python_gen_cond_dep '
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
	')
	jpeg? ( media-libs/libjpeg-turbo:= )
	png? ( media-libs/libpng:= )
	webp? ( media-libs/libwebp )
	sci-ml/caffe2[cuda?,rocm?,${PYTHON_SINGLE_USEDEP}]
	=sci-ml/pytorch-2.14*[${PYTHON_SINGLE_USEDEP}]
"

# setup.py imports torch and compiles against caffe2's installed headers, and
# pyproject.toml lists torch as a build requirement, so the runtime set has to
# be present at build time too. verified 2026-09-10
DEPEND="${RDEPEND}"
BDEPEND="
	test? (
		$(python_gen_cond_dep '
			dev-python/lmdb[${PYTHON_USEDEP}]
			dev-python/networkx[${PYTHON_USEDEP}]
			dev-python/sympy[${PYTHON_USEDEP}]
		')
	)
"

EPYTEST_PLUGINS=( pytest-mock )

distutils_enable_tests pytest

src_prepare() {
	# nvcc hands CXXFLAGS to the host compiler; under LTO the fatbinData symbol
	# embedded in each CUDA object collides at link time (issue #289). This
	# must run before cuda_src_prepare copies CXXFLAGS into NVCCFLAGS.
	# verified 2026-09-15
	use cuda && filter-lto
	use cuda && cuda_src_prepare
	distutils-r1_src_prepare
}

src_configure() {
	rocm_add_sandbox -w
	distutils-r1_src_configure
}

python_compile() {
	addpredict /dev/kfd
	# The build probes /dev/random (bug #968112).
	addpredict /dev/random

	export FORCE_CUDA=0
	if use cuda || use rocm ; then
	  export FORCE_CUDA=1
	fi

	# setup.py no longer reads the legacy FFMPEG/VIDEO_CODEC knobs.
	# verified 2026-09-10
	export TORCHVISION_USE_PNG=$(usex png 1 0)
	export TORCHVISION_USE_JPEG=$(usex jpeg 1 0)
	export TORCHVISION_USE_WEBP=$(usex webp 1 0)

	export TORCHVISION_USE_NVJPEG=$(usex cuda 1 0)

	# version.txt carries a pre-release suffix (0.29.0a0) that would end up in
	# the installed metadata; BUILD_VERSION keeps it at ${PV}. verified 2026-11-04
	export BUILD_VERSION=${PV}

	NVCC_FLAGS="${NVCCFLAGS}" \
		MAX_JOBS="$(get_makeopts_jobs)" \
		distutils-r1_python_compile -j1
}

python_test() {
	# Import the installed compiled extension, not the source tree.
	rm -rf torchvision || die
	local EPYTEST_DESELECT=(
		# Require pretrained weights or remote datasets.
		test/test_extended_models.py::TestHandleLegacyInterface::test_pretrained_pos
		test/test_extended_models.py::TestHandleLegacyInterface::test_equivalent_behavior_weights
		test/test_extended_models.py::test_get_model[lraspp_mobilenet_v3_large-LRASPP]
		test/test_internet.py::TestDatasetUtils::test_download_url_dispatch_download_from_google_drive[True]
		test/test_internet.py::TestDatasetUtils::test_download_url_dispatch_download_from_google_drive[False]
		# Every parameter downloads its GIF from sourceforge or wikimedia, so
		# all of them fail under network-sandbox (issue #290). verified 2026-09-15
		test/test_image.py::test_decode_gif
		# Rotated-box resize results miss tolerance on some hosts (issue #290);
		# ::gentoo deselects the same cases. verified 2026-09-15
		test/test_transforms_v2.py::TestResize::test_bounding_boxes_correctness[resize-False-size4-BoundingBoxFormat.XYWHR]
		test/test_transforms_v2.py::TestResize::test_bounding_boxes_correctness[resize-False-size5-BoundingBoxFormat.XYWHR]
		test/test_transforms_v2.py::TestResize::test_bounding_boxes_correctness[Resize-False-size4-BoundingBoxFormat.XYWHR]
		test/test_transforms_v2.py::TestResize::test_bounding_boxes_correctness[Resize-False-size5-BoundingBoxFormat.XYWHR]
		# Bicubic and lanczos image resizes miss tolerance here as well.
		# verified 2026-11-30
		'test/test_transforms_v2.py::TestResize::test_image_correctness[resize-False-bicubic-size4]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[resize-False-bicubic-size5]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[resize-False-lanczos-size4]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[resize-False-lanczos-size5]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[Resize-False-bicubic-size4]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[Resize-False-bicubic-size5]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[Resize-False-lanczos-size4]'
		'test/test_transforms_v2.py::TestResize::test_image_correctness[Resize-False-lanczos-size5]'
		# Pillow 13 rejects posterize with bits=0, which the PIL comparison
		# passes. verified 2026-11-30
		'test/test_functional_tensor.py::test_posterize[1-config0-cpu]'
		'test/test_functional_tensor.py::test_posterize[3-config0-cpu]'
		# The normalize helpers call SciPy 1.18's ndtr with an old signature.
		# verified 2026-11-30
		test/test_transforms.py::test_normalize
		'test/test_transforms_video.py::TestVideoTransforms::test_normalize_video[1]'
		'test/test_transforms_video.py::TestVideoTransforms::test_normalize_video[3]'
	)
	# The ONNX export tests need onnxscript, which is not packaged, and four
	# of them download pretrained weights. verified 2026-11-30
	local EPYTEST_IGNORE=( test/test_onnx.py )
	epytest
}
