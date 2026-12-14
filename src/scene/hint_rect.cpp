#include "scene/hint_rect.h"

#include "config/config.h"
#include "output/output.h"
#include "scene/color.h"
#include "server/server.h"

// clang-format off
#include <algorithm>
#include "wlr.h"
// clang-format on

namespace umbriel {

  namespace {
    constexpr int kFadeMs = 100;

    bool sameBox(const wlr_box& left, const wlr_box& right) {
      return left.x == right.x && left.y == right.y && left.width == right.width && left.height == right.height;
    }
  } // namespace

  HintRect::HintRect(Server& server, wlr_scene_tree* parent) : m_server(&server), m_parent(parent) {
    m_server->registerAnimatable(this);
  }

  HintRect::~HintRect() {
    m_server->unregisterAnimatable(this);
    hideImmediate();
    if (m_tree != nullptr) {
      wlr_scene_node_destroy(&m_tree->node);
      m_tree = nullptr;
      m_rect = nullptr;
    }
  }

  void HintRect::ensureScene() {
    if (m_tree != nullptr) {
      return;
    }
    m_tree = wlr_scene_tree_create(m_parent);
    float color[4]{};
    premultiplied(color, config().colors.insertHint, 0.0F);
    m_rect = wlr_scene_rect_create(m_tree, 1, 1, color);
    m_rect->accepts_input = false;
    wlr_scene_node_set_enabled(&m_tree->node, false);
  }

  void HintRect::show(Output* output, const wlr_box& box, int cornerRadius) {
    if (box.width <= 0 || box.height <= 0) {
      hideImmediate();
      return;
    }

    ensureScene();
    wlr_scene_rect_set_corner_radius(m_rect, cornerRadius);

    if (!m_visible) {
      wlr_scene_node_set_enabled(&m_tree->node, true);
      m_targetBox = box;
      m_alpha.snap(0.0);
      m_alpha.retarget(1.0, kFadeMs, Easing::EaseOutCubic);
      m_visible = true;
    } else if (output != m_output || !sameBox(box, m_targetBox)) {
      m_targetBox = box;
    }

    m_output = output;
    applyState();
    wlr_scene_node_raise_to_top(&m_tree->node);
    wlr_output_schedule_frame(output->wlr());
  }

  void HintRect::hideImmediate() {
    m_alpha.snap(0.0);
    if (m_tree != nullptr) {
      wlr_scene_node_set_enabled(&m_tree->node, false);
    }
    m_visible = false;
    m_output = nullptr;
  }

  bool HintRect::tickAnimations(double nowMsec) {
    if (m_alpha.tick(nowMsec)) {
      applyState();
    }
    return hasActiveAnimations();
  }

  bool HintRect::hasActiveAnimations() const { return m_alpha.animating(); }

  void HintRect::applyState() {
    wlr_scene_node_set_position(&m_tree->node, m_targetBox.x, m_targetBox.y);
    wlr_scene_rect_set_size(m_rect, std::max(1, m_targetBox.width), std::max(1, m_targetBox.height));
    float color[4]{};
    premultiplied(color, config().colors.insertHint, static_cast<float>(m_alpha.current()));
    wlr_scene_rect_set_color(m_rect, color);
  }

} // namespace umbriel
